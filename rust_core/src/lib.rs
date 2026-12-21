use base64::{engine::general_purpose::STANDARD as B64, Engine as _};
use chacha20poly1305::{
    aead::{Aead, KeyInit, OsRng},
    ChaCha20Poly1305, Nonce,
};
use iroh::{endpoint::presets, Endpoint, EndpointId, SecretKey};
use rand::RngCore;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::ffi::{CStr, CString};
use std::os::raw::c_char;
use std::path::PathBuf;
use std::str::FromStr;
use std::sync::{Arc, OnceLock};
use tokio::runtime::Runtime;
use x25519_dalek::{PublicKey, StaticSecret};

const P2P_ALPN: &[u8] = b"p2p-direct/msg/1";

static TOKIO_RT: OnceLock<Runtime> = OnceLock::new();
static IROH_ENDPOINT: OnceLock<Endpoint> = OnceLock::new();

fn runtime() -> &'static Runtime {
    TOKIO_RT.get_or_init(|| {
        tokio::runtime::Builder::new_multi_thread()
            .worker_threads(2)
            .enable_all()
            .build()
            .expect("Failed to build Tokio runtime")
    })
}

#[derive(Serialize, Deserialize)]
struct IdentityBundle {
    node_id: String,
    public_key_b64: String,
    secret_key_b64: String,
    iroh_id: String,
}

#[derive(Serialize, Deserialize)]
struct EncryptedPacket {
    nonce_b64: String,
    ciphertext_b64: String,
}

fn to_c_string(s: String) -> *mut c_char {
    CString::new(s).unwrap_or_else(|_| CString::new("{}").unwrap()).into_raw()
}

fn from_c_str(ptr: *const c_char) -> String {
    if ptr.is_null() {
        return String::new();
    }
    unsafe { CStr::from_ptr(ptr).to_string_lossy().into_owned() }
}

fn iroh_secret_from_b64(my_secret_b64: &str) -> Result<SecretKey, String> {
    let sec_bytes = B64.decode(my_secret_b64).map_err(|e| e.to_string())?;
    if sec_bytes.len() != 32 {
        return Err("Invalid 32-byte secret key".to_string());
    }
    let mut hasher = Sha256::new();
    hasher.update(b"P2P-DIRECT-IROH-ED25519-V1:");
    hasher.update(&sec_bytes);
    let derived = hasher.finalize();
    let mut arr = [0u8; 32];
    arr.copy_from_slice(&derived);
    Ok(SecretKey::from_bytes(&arr))
}

#[no_mangle]
pub extern "C" fn p2p_generate_identity() -> *mut c_char {
    let secret = StaticSecret::random_from_rng(OsRng);
    let public = PublicKey::from(&secret);
    let mut hasher = Sha256::new();
    hasher.update(public.as_bytes());
    let digest = hasher.finalize();
    let hex_id: String = digest[..6].iter().map(|b| format!("{:02X}", b)).collect();
    let formatted_id = format!("{}-{}-{}", &hex_id[0..4], &hex_id[4..8], &hex_id[8..12]);

    let sec_b64 = B64.encode(secret.to_bytes());
    let iroh_id = iroh_secret_from_b64(&sec_b64)
        .map(|sk| sk.public().to_string())
        .unwrap_or_default();

    let bundle = IdentityBundle {
        node_id: formatted_id,
        public_key_b64: B64.encode(public.as_bytes()),
        secret_key_b64: sec_b64,
        iroh_id,
    };
    to_c_string(serde_json::to_string(&bundle).unwrap_or_else(|_| "{}".to_string()))
}

#[no_mangle]
pub extern "C" fn p2p_get_iroh_id(my_secret_b64: *const c_char) -> *mut c_char {
    let sec = from_c_str(my_secret_b64);
    let id_str = iroh_secret_from_b64(&sec)
        .map(|sk| sk.public().to_string())
        .unwrap_or_default();
    to_c_string(id_str)
}

#[no_mangle]
pub extern "C" fn p2p_start_iroh_node(
    my_secret_b64: *const c_char,
    inbox_dir: *const c_char,
) -> *mut c_char {
    let sec = from_c_str(my_secret_b64);
    let inbox = PathBuf::from(from_c_str(inbox_dir));

    if let Some(ep) = IROH_ENDPOINT.get() {
        let ep_clone = ep.clone();
        runtime().spawn(async move {
            ep_clone.network_change().await;
        });
        return to_c_string(serde_json::json!({ "ok": true, "iroh_id": ep.id().to_string() }).to_string());
    }

    let sk = match iroh_secret_from_b64(&sec) {
        Ok(k) => k,
        Err(e) => return to_c_string(serde_json::json!({ "error": e }).to_string()),
    };

    let rt = runtime();
    let bind_res = rt.block_on(async {
        tokio::time::timeout(std::time::Duration::from_secs(15), async {
            let ep = Endpoint::builder(presets::N0)
                .secret_key(sk)
                .alpns(vec![P2P_ALPN.to_vec()])
                .bind()
                .await
                .map_err(|e| e.to_string())?;
            let _ = tokio::time::timeout(std::time::Duration::from_secs(8), ep.online()).await;
            Ok::<Endpoint, String>(ep)
        })
        .await
    });

    match bind_res {
        Ok(Ok(ep)) => {
            let my_id = ep.id().to_string();
            if IROH_ENDPOINT.set(ep.clone()).is_ok() {
                let inbox_arc = Arc::new(inbox);
                rt.spawn(async move {
                    let _ = tokio::fs::create_dir_all(&*inbox_arc).await;
                    while let Some(incoming) = ep.accept().await {
                        let dir = inbox_arc.clone();
                        tokio::spawn(async move {
                            if let Ok(conn) = incoming.await {
                                if let Ok(mut recv) = conn.accept_uni().await {
                                    if let Ok(bytes) = recv.read_to_end(512 * 1024 * 1024).await {
                                        if !bytes.is_empty() {
                                            let ts = std::time::SystemTime::now()
                                                .duration_since(std::time::UNIX_EPOCH)
                                                .map(|d| d.as_micros())
                                                .unwrap_or(0);
                                            let file_path = dir.join(format!("iroh_in_{}.json", ts));
                                            let _ = tokio::fs::write(file_path, bytes).await;
                                        }
                                    }
                                }
                            }
                        });
                    }
                });
            }
            to_c_string(serde_json::json!({ "ok": true, "iroh_id": my_id }).to_string())
        }
        Ok(Err(e)) => to_c_string(serde_json::json!({ "error": e.to_string() }).to_string()),
        Err(_) => to_c_string(serde_json::json!({ "error": "bind_timeout" }).to_string()),
    }
}

#[no_mangle]
pub extern "C" fn p2p_send_iroh_envelope(
    peer_iroh_id: *const c_char,
    envelope_json: *const c_char,
) -> *mut c_char {
    let peer_str = from_c_str(peer_iroh_id);
    let payload = from_c_str(envelope_json);

    let ep = match IROH_ENDPOINT.get() {
        Some(e) => e.clone(),
        None => return to_c_string(r#"{"ok":false,"error":"Iroh endpoint not started"}"#.to_string()),
    };

    let peer_id = match EndpointId::from_str(peer_str.trim()) {
        Ok(id) => id,
        Err(e) => return to_c_string(serde_json::json!({ "ok": false, "error": e.to_string() }).to_string()),
    };

    static ACTIVE_CONNS: std::sync::OnceLock<std::sync::Mutex<std::collections::HashMap<String, iroh::endpoint::Connection>>> = std::sync::OnceLock::new();
    let conns_map = ACTIVE_CONNS.get_or_init(|| std::sync::Mutex::new(std::collections::HashMap::new()));
    let key = peer_str.trim().to_string();

    let send_res = runtime().block_on(async move {
        tokio::time::timeout(std::time::Duration::from_secs(20), async move {
            let _ = tokio::time::timeout(std::time::Duration::from_secs(4), ep.online()).await;
            let mut cached = conns_map.lock().ok().and_then(|m| m.get(&key).cloned());
            if let Some(ref c) = cached {
                if c.close_reason().is_some() {
                    cached = None;
                }
            }
            if let Some(c) = cached {
                if let Ok(mut send) = c.open_uni().await {
                    if send.write_all(payload.as_bytes()).await.is_ok() && send.finish().is_ok() {
                        let _ = tokio::time::timeout(std::time::Duration::from_secs(6), send.stopped()).await;
                        return Ok::<(), String>(());
                    }
                }
                if let Ok(mut m) = conns_map.lock() { m.remove(&key); }
            }
            let new_c = ep.connect(peer_id, P2P_ALPN).await.map_err(|e| e.to_string())?;
            if let Ok(mut m) = conns_map.lock() {
                m.insert(key.clone(), new_c.clone());
            }
            let mut send = new_c.open_uni().await.map_err(|e| e.to_string())?;
            send.write_all(payload.as_bytes()).await.map_err(|e| e.to_string())?;
            send.finish().map_err(|e| e.to_string())?;
            let _ = tokio::time::timeout(std::time::Duration::from_secs(8), send.stopped()).await;
            Ok(())
        })
        .await
    });

    match send_res {
        Ok(Ok(())) => to_c_string(r#"{"ok":true}"#.to_string()),
        Ok(Err(e)) => to_c_string(serde_json::json!({ "ok": false, "error": e }).to_string()),
        Err(_) => to_c_string(r#"{"ok":false,"error":"send_timeout"}"#.to_string()),
    }
}


#[no_mangle]
pub extern "C" fn p2p_encrypt_text(
    my_secret_b64: *const c_char,
    peer_public_b64: *const c_char,
    plain_text: *const c_char,
) -> *mut c_char {
    let sec_str = from_c_str(my_secret_b64);
    let pub_str = from_c_str(peer_public_b64);
    let plain = from_c_str(plain_text);

    let sec_bytes = match B64.decode(sec_str.trim()) {
        Ok(b) if b.len() == 32 => b,
        _ => return to_c_string(r#"{"error":"invalid_secret"}"#.to_string()),
    };
    let pub_bytes = match B64.decode(pub_str.trim()) {
        Ok(b) if b.len() == 32 => b,
        _ => return to_c_string(r#"{"error":"invalid_public"}"#.to_string()),
    };

    let mut sec_arr = [0u8; 32];
    sec_arr.copy_from_slice(&sec_bytes);
    let mut pub_arr = [0u8; 32];
    pub_arr.copy_from_slice(&pub_bytes);

    let secret = StaticSecret::from(sec_arr);
    let peer_pub = PublicKey::from(pub_arr);
    let shared = secret.diffie_hellman(&peer_pub);

    let mut hasher = Sha256::new();
    hasher.update(b"P2P-DIRECT-E2E-CHACHA20-V1:");
    hasher.update(shared.as_bytes());
    let key_bytes = hasher.finalize();

    let cipher = match ChaCha20Poly1305::new_from_slice(&key_bytes) {
        Ok(c) => c,
        Err(_) => return to_c_string(r#"{"error":"cipher_init"}"#.to_string()),
    };

    let mut nonce_bytes = [0u8; 12];
    OsRng.fill_bytes(&mut nonce_bytes);
    let nonce = Nonce::from_slice(&nonce_bytes);

    match cipher.encrypt(nonce, plain.as_bytes()) {
        Ok(ct) => {
            let pkt = EncryptedPacket {
                nonce_b64: B64.encode(nonce_bytes),
                ciphertext_b64: B64.encode(ct),
            };
            to_c_string(serde_json::to_string(&pkt).unwrap_or_else(|_| "{}".to_string()))
        }
        Err(_) => to_c_string(r#"{"error":"encrypt_failed"}"#.to_string()),
    }
}

#[no_mangle]
pub extern "C" fn p2p_decrypt_text(
    my_secret_b64: *const c_char,
    peer_public_b64: *const c_char,
    packet_json: *const c_char,
) -> *mut c_char {
    let sec_str = from_c_str(my_secret_b64);
    let pub_str = from_c_str(peer_public_b64);
    let pkt_str = from_c_str(packet_json);

    let pkt: EncryptedPacket = match serde_json::from_str(&pkt_str) {
        Ok(p) => p,
        Err(_) => return to_c_string(r#"{"error":"invalid_packet"}"#.to_string()),
    };

    let sec_bytes = match B64.decode(sec_str.trim()) {
        Ok(b) if b.len() == 32 => b,
        _ => return to_c_string(r#"{"error":"invalid_secret"}"#.to_string()),
    };
    let pub_bytes = match B64.decode(pub_str.trim()) {
        Ok(b) if b.len() == 32 => b,
        _ => return to_c_string(r#"{"error":"invalid_public"}"#.to_string()),
    };
    let nonce_bytes = match B64.decode(pkt.nonce_b64.trim()) {
        Ok(b) if b.len() == 12 => b,
        _ => return to_c_string(r#"{"error":"invalid_nonce"}"#.to_string()),
    };
    let ct_bytes = match B64.decode(pkt.ciphertext_b64.trim()) {
        Ok(b) => b,
        _ => return to_c_string(r#"{"error":"invalid_ciphertext"}"#.to_string()),
    };

    let mut sec_arr = [0u8; 32];
    sec_arr.copy_from_slice(&sec_bytes);
    let mut pub_arr = [0u8; 32];
    pub_arr.copy_from_slice(&pub_bytes);

    let secret = StaticSecret::from(sec_arr);
    let peer_pub = PublicKey::from(pub_arr);
    let shared = secret.diffie_hellman(&peer_pub);

    let mut hasher = Sha256::new();
    hasher.update(b"P2P-DIRECT-E2E-CHACHA20-V1:");
    hasher.update(shared.as_bytes());
    let key_bytes = hasher.finalize();

    let cipher = match ChaCha20Poly1305::new_from_slice(&key_bytes) {
        Ok(c) => c,
        Err(_) => return to_c_string(r#"{"error":"cipher_init"}"#.to_string()),
    };

    let nonce = Nonce::from_slice(&nonce_bytes);
    match cipher.decrypt(nonce, ct_bytes.as_ref()) {
        Ok(plain_bytes) => {
            let text = String::from_utf8_lossy(&plain_bytes).into_owned();
            to_c_string(text)
        }
        Err(_) => to_c_string(r#"{"error":"decrypt_failed"}"#.to_string()),
    }
}

#[no_mangle]
pub extern "C" fn p2p_free_string(ptr: *mut c_char) {
    if !ptr.is_null() {
        unsafe {
            let _ = CString::from_raw(ptr);
        }
    }
}



#[no_mangle]
pub extern "system" fn Java_io_github_alsawagh8_p2p_1messenger_SilentSyncRunner_nativeSyncNow<'local>(
    mut env: jni::JNIEnv<'local>,
    _class: jni::objects::JClass<'local>,
    sec_b64: jni::objects::JString<'local>,
    inbox_path: jni::objects::JString<'local>,
) -> jni::sys::jboolean {
    let sec: String = match env.get_string(&sec_b64) {
        Ok(s) => s.into(),
        Err(_) => return 0,
    };
    let inbox: String = match env.get_string(&inbox_path) {
        Ok(s) => s.into(),
        Err(_) => return 0,
    };
    if sec.is_empty() || inbox.is_empty() {
        return 0;
    }
    let c_sec = CString::new(sec).unwrap_or_default();
    let c_inbox = CString::new(inbox).unwrap_or_default();
    let res_ptr = p2p_start_iroh_node(c_sec.as_ptr(), c_inbox.as_ptr());
    p2p_free_string(res_ptr);
    std::thread::sleep(std::time::Duration::from_secs(6));
    1
}
