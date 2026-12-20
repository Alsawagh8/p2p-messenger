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
        return to_c_string(serde_json::json!({ "ok": true, "iroh_id": ep.id().to_string() }).to_string());
    }

    let sk = match iroh_secret_from_b64(&sec) {
        Ok(k) => k,
        Err(e) => return to_c_string(serde_json::json!({ "error": e }).to_string()),
    };

    let rt = runtime();
    let bind_res = rt.block_on(async {
        Endpoint::builder(presets::N0)
            .secret_key(sk)
            .alpns(vec![P2P_ALPN.to_vec(), b"p2p-media/1".to_vec()])
            .bind()
            .await
    });

    match bind_res {
        Ok(ep) => {
            let my_id = ep.id().to_string();
            let _ = IROH_ENDPOINT.set(ep.clone());
            let inbox_arc = Arc::new(inbox);
            rt.spawn(async move {
                let _ = tokio::fs::create_dir_all(&*inbox_arc).await;
                while let Some(incoming) = ep.accept().await {
                    let dir = inbox_arc.clone();
                    tokio::spawn(async move {
                        if let Ok(conn) = incoming.await {
                        if conn.alpn() == b"p2p-media/1" {
                            while let Ok(mut recv) = conn.accept_uni().await {
                                if let Ok(bytes) = recv.read_to_end(1024 * 1024).await {
                                    if let Ok(txt) = String::from_utf8(bytes) {
                                        if let Ok(mut q) = media_q().lock() {
                                            if q.len() > 50 { q.pop_front(); }
                                            q.push_back(txt);
                                        }
                                    }
                                }
                            }
                            return;
                        }
                            if let Ok(mut recv) = conn.accept_uni().await {
                                // Allow up to 64 MB per P2P transfer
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
            to_c_string(serde_json::json!({ "ok": true, "iroh_id": my_id }).to_string())
        }
        Err(e) => to_c_string(serde_json::json!({ "error": e.to_string() }).to_string()),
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

    runtime().spawn(async move {
        let _ = tokio::time::timeout(std::time::Duration::from_secs(600), async move {
            let mut cached = conns_map.lock().ok().and_then(|m| m.get(&key).cloned());
            if let Some(ref c) = cached {
                if c.close_reason().is_some() {
                    cached = None;
                }
            }
            let conn = match cached {
                Some(c) => Ok(c),
                None => match ep.connect(peer_id, P2P_ALPN).await {
                    Ok(new_c) => {
                        if let Ok(mut m) = conns_map.lock() {
                            m.insert(key.clone(), new_c.clone());
                        }
                        Ok(new_c)
                    }
                    Err(e) => Err(e),
                },
            };
            if let Ok(c) = conn {
                match c.open_uni().await {
                    Ok(mut send) => {
                        let _ = send.write_all(payload.as_bytes()).await;
                        let _ = send.finish();
                    }
                    Err(_) => {
                        if let Ok(mut m) = conns_map.lock() {
                            m.remove(&key);
                        }
                    }
                }
            }
        })
        .await;
    });

    to_c_string(r#"{"ok":true}"#.to_string())
}

fn derive_shared_key(my_secret_b64: &str, peer_public_b64: &str) -> Result<[u8; 32], String> {
    let sec_bytes = B64.decode(my_secret_b64).map_err(|e| e.to_string())?;
    let pub_bytes = B64.decode(peer_public_b64).map_err(|e| e.to_string())?;
    if sec_bytes.len() != 32 || pub_bytes.len() != 32 {
        return Err("Invalid X25519 key length".to_string());
    }
    let mut sec_arr = [0u8; 32];
    let mut pub_arr = [0u8; 32];
    sec_arr.copy_from_slice(&sec_bytes);
    pub_arr.copy_from_slice(&pub_bytes);

    let secret = StaticSecret::from(sec_arr);
    let peer_pub = PublicKey::from(pub_arr);
    let shared = secret.diffie_hellman(&peer_pub);

    let mut hasher = Sha256::new();
    hasher.update(b"P2P-MESSENGER-E2EE-V1:");
    hasher.update(shared.as_bytes());
    let out = hasher.finalize();
    let mut key = [0u8; 32];
    key.copy_from_slice(&out);
    Ok(key)
}

#[no_mangle]
pub extern "C" fn p2p_encrypt_text(
    my_secret_b64: *const c_char,
    peer_public_b64: *const c_char,
    plaintext: *const c_char,
) -> *mut c_char {
    let sec = from_c_str(my_secret_b64);
    let pub_k = from_c_str(peer_public_b64);
    let plain = from_c_str(plaintext);

    let res = (|| -> Result<String, String> {
        let key = derive_shared_key(&sec, &pub_k)?;
        let cipher = ChaCha20Poly1305::new_from_slice(&key).map_err(|e| e.to_string())?;
        let mut nonce_bytes = [0u8; 12];
        OsRng.fill_bytes(&mut nonce_bytes);
        let nonce = Nonce::from_slice(&nonce_bytes);
        let ct = cipher
            .encrypt(nonce, plain.as_bytes())
            .map_err(|e| e.to_string())?;
        let pkt = EncryptedPacket {
            nonce_b64: B64.encode(nonce_bytes),
            ciphertext_b64: B64.encode(ct),
        };
        serde_json::to_string(&pkt).map_err(|e| e.to_string())
    })();

    match res {
        Ok(json) => to_c_string(json),
        Err(err) => to_c_string(format!(r#"{{"error":"{}"}}"#, err)),
    }
}

#[no_mangle]
pub extern "C" fn p2p_decrypt_text(
    my_secret_b64: *const c_char,
    peer_public_b64: *const c_char,
    packet_json: *const c_char,
) -> *mut c_char {
    let sec = from_c_str(my_secret_b64);
    let pub_k = from_c_str(peer_public_b64);
    let pkt_str = from_c_str(packet_json);

    let res = (|| -> Result<String, String> {
        let pkt: EncryptedPacket = serde_json::from_str(&pkt_str).map_err(|e| e.to_string())?;
        let key = derive_shared_key(&sec, &pub_k)?;
        let cipher = ChaCha20Poly1305::new_from_slice(&key).map_err(|e| e.to_string())?;
        let nonce_bytes = B64.decode(&pkt.nonce_b64).map_err(|e| e.to_string())?;
        let ct_bytes = B64.decode(&pkt.ciphertext_b64).map_err(|e| e.to_string())?;
        if nonce_bytes.len() != 12 {
            return Err("Invalid nonce length".to_string());
        }
        let nonce = Nonce::from_slice(&nonce_bytes);
        let plain_bytes = cipher
            .decrypt(nonce, ct_bytes.as_ref())
            .map_err(|_| "Decryption failed".to_string())?;
        String::from_utf8(plain_bytes).map_err(|e| e.to_string())
    })();

    match res {
        Ok(text) => to_c_string(serde_json::json!({ "text": text }).to_string()),
        Err(err) => to_c_string(serde_json::json!({ "error": err }).to_string()),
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


static MEDIA_QUEUE: std::sync::OnceLock<std::sync::Mutex<std::collections::VecDeque<String>>> = std::sync::OnceLock::new();
fn media_q() -> &'static std::sync::Mutex<std::collections::VecDeque<String>> {
    MEDIA_QUEUE.get_or_init(|| std::sync::Mutex::new(std::collections::VecDeque::with_capacity(64)))
}

#[no_mangle]
pub extern "C" fn p2p_push_media_packet(peer_iroh_id: *const c_char, packet_json: *const c_char) -> *mut c_char {
    let peer_str = from_c_str(peer_iroh_id);
    let payload = from_c_str(packet_json);
    let ep = match IROH_ENDPOINT.get() { Some(e) => e.clone(), None => return to_c_string("{}".to_string()) };
    let peer_id = match EndpointId::from_str(peer_str.trim()) { Ok(id) => id, Err(_) => return to_c_string("{}".to_string()) };
    static MEDIA_CONNS: std::sync::OnceLock<std::sync::Mutex<std::collections::HashMap<String, iroh::endpoint::Connection>>> = std::sync::OnceLock::new();
    let cmap = MEDIA_CONNS.get_or_init(|| std::sync::Mutex::new(std::collections::HashMap::new()));
    let key = peer_str.trim().to_string();
    runtime().spawn(async move {
        let mut cached = cmap.lock().ok().and_then(|m| m.get(&key).cloned());
        if let Some(ref c) = cached { if c.close_reason().is_some() { cached = None; } }
        let conn = match cached {
            Some(c) => Ok(c),
            None => match ep.connect(peer_id, b"p2p-media/1").await {
                Ok(nc) => { if let Ok(mut m) = cmap.lock() { m.insert(key.clone(), nc.clone()); } Ok(nc) }
                Err(e) => Err(e),
            },
        };
        if let Ok(c) = conn {
            if let Ok(mut s) = c.open_uni().await {
                let _ = s.write_all(payload.as_bytes()).await;
                let _ = s.finish();
            } else if let Ok(mut m) = cmap.lock() { m.remove(&key); }
        }
    });
    to_c_string(r#"{"ok":true}"#.to_string())
}

#[no_mangle]
pub extern "C" fn p2p_poll_media_packets() -> *mut c_char {
    let mut out = Vec::new();
    if let Ok(mut q) = media_q().lock() {
        while let Some(item) = q.pop_front() { out.push(item); }
    }
    to_c_string(serde_json::to_string(&out).unwrap_or_else(|_| "[]".to_string()))
}
