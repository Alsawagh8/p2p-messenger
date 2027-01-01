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
use tokio::io::{AsyncReadExt, AsyncWriteExt};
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

static IROH_STARTING: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);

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
        Err(e) => return to_c_string(serde_json::json!({ "ok": false, "error": e }).to_string()),
    };

    let my_id = sk.public().to_string();
    if IROH_STARTING.swap(true, std::sync::atomic::Ordering::SeqCst) {
        return to_c_string(serde_json::json!({ "ok": true, "starting": true, "iroh_id": my_id }).to_string());
    }

    let rt = runtime();
    rt.spawn(async move {
        let bind_res = tokio::time::timeout(
            std::time::Duration::from_secs(20),
            Endpoint::builder(presets::N0)
                .secret_key(sk)
                .alpns(vec![P2P_ALPN.to_vec()])
                .bind(),
        )
        .await;

        match bind_res {
            Ok(Ok(ep)) => {
                let _ = tokio::time::timeout(std::time::Duration::from_secs(6), ep.online()).await;
                if IROH_ENDPOINT.set(ep.clone()).is_ok() {
                    let ep_keep = ep.clone();
                    tokio::spawn(async move {
                        let mut interval = tokio::time::interval(std::time::Duration::from_secs(45));
                        loop {
                            interval.tick().await;
                            ep_keep.network_change().await;
                        }
                    });
                    let inbox_arc = Arc::new(inbox);
                    let _ = tokio::fs::create_dir_all(&*inbox_arc).await;
                    while let Some(incoming) = ep.accept().await {
                        let dir = inbox_arc.clone();
                        tokio::spawn(async move {
                            if let Ok(conn) = incoming.await {
                                if let Ok(mut recv) = conn.accept_uni().await {
                                    let ts = std::time::SystemTime::now()
                                        .duration_since(std::time::UNIX_EPOCH)
                                        .map(|d| d.as_micros())
                                        .unwrap_or(0);
                                    let mut magic = [0u8; 4];
                                    if recv.read_exact(&mut magic).await.is_ok() {
                                        if &magic == b"P2PB" {
                                            let mut len_buf = [0u8; 4];
                                            if recv.read_exact(&mut len_buf).await.is_ok() {
                                                let h_len = u32::from_be_bytes(len_buf) as usize;
                                                if h_len > 0 && h_len < 2 * 1024 * 1024 {
                                                    let mut h_bytes = vec![0u8; h_len];
                                                    if recv.read_exact(&mut h_bytes).await.is_ok() {
                                                        if let Ok(mut meta) = serde_json::from_slice::<serde_json::Value>(&h_bytes) {
                                                            let orig_name = meta.get("fileName").and_then(|v| v.as_str()).unwrap_or("file.bin");
                                                            let safe_name: String = orig_name.chars().map(|c| if c.is_ascii_alphanumeric() || c == '.' || c == '_' || c == '-' { c } else { '_' }).collect();
                                                            let media_path = dir.join(format!("stream_{}_{}", ts, safe_name));
                                                            if let Ok(mut out_f) = tokio::fs::File::create(&media_path).await {
                                                                if let Ok(written) = tokio::io::copy(&mut recv, &mut out_f).await {
                                                                    if written > 0 {
                                                                        meta["savedFilePath"] = serde_json::Value::String(media_path.to_string_lossy().to_string());
                                                                    } else {
                                                                        let _ = tokio::fs::remove_file(&media_path).await;
                                                                    }
                                                                }
                                                            }
                                                            let env_path = dir.join(format!("iroh_in_{}.json", ts));
                                                            let _ = tokio::fs::write(env_path, meta.to_string()).await;
                                                        }
                                                    }
                                                }
                                            }
                                        } else {
                                            let mut all = magic.to_vec();
                                            if let Ok(rest) = recv.read_to_end(32 * 1024 * 1024).await {
                                                all.extend_from_slice(&rest);
                                                let file_path = dir.join(format!("iroh_in_{}.json", ts));
                                                let _ = tokio::fs::write(file_path, all).await;
                                            }
                                        }
                                    }
                                }
                            }
                        });
                    }
                }
            }
            _ => {
                IROH_STARTING.store(false, std::sync::atomic::Ordering::SeqCst);
            }
        }
    });

    to_c_string(serde_json::json!({ "ok": true, "starting": true, "iroh_id": my_id }).to_string())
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
        None => return to_c_string(r#"{"ok":false,"error":"Iroh connecting"}"#.to_string()),
    };
    let peer_id = match EndpointId::from_str(peer_str.trim()) {
        Ok(id) => id,
        Err(e) => return to_c_string(serde_json::json!({ "ok": false, "error": e.to_string() }).to_string()),
    };
    let send_res = runtime().block_on(async move {
        tokio::time::timeout(std::time::Duration::from_secs(45), async move {
            let conn = match tokio::time::timeout(std::time::Duration::from_secs(6), ep.connect(peer_id, P2P_ALPN)).await {
                Ok(Ok(c)) => c,
                _ => {
                    ep.network_change().await;
                    ep.connect(peer_id, P2P_ALPN).await.map_err(|e| e.to_string())?
                }
            };
            let mut send = conn.open_uni().await.map_err(|e| e.to_string())?;
            send.write_all(payload.as_bytes()).await.map_err(|e| e.to_string())?;
            send.finish().map_err(|e| e.to_string())?;
            let _ = tokio::time::timeout(std::time::Duration::from_secs(15), send.stopped()).await;
            Ok::<(), String>(())
        }).await
    });
    match send_res {
        Ok(Ok(())) => to_c_string(r#"{"ok":true}"#.to_string()),
        Ok(Err(e)) => to_c_string(serde_json::json!({ "ok": false, "error": e }).to_string()),
        Err(_) => to_c_string(r#"{"ok":false,"error":"send_timeout"}"#.to_string()),
    }
}

#[no_mangle]
pub extern "C" fn p2p_send_iroh_file_stream(
    peer_iroh_id: *const c_char,
    header_json: *const c_char,
    file_path: *const c_char,
) -> *mut c_char {
    let peer_str = from_c_str(peer_iroh_id);
    let header = from_c_str(header_json);
    let fpath = from_c_str(file_path);
    let ep = match IROH_ENDPOINT.get() {
        Some(e) => e.clone(),
        None => return to_c_string(r#"{"ok":false,"error":"Iroh connecting"}"#.to_string()),
    };
    let peer_id = match EndpointId::from_str(peer_str.trim()) {
        Ok(id) => id,
        Err(e) => return to_c_string(serde_json::json!({ "ok": false, "error": e.to_string() }).to_string()),
    };
    let send_res = runtime().block_on(async move {
        tokio::time::timeout(std::time::Duration::from_secs(180), async move {
            let conn = match tokio::time::timeout(std::time::Duration::from_secs(6), ep.connect(peer_id, P2P_ALPN)).await {
                Ok(Ok(c)) => c,
                _ => {
                    ep.network_change().await;
                    ep.connect(peer_id, P2P_ALPN).await.map_err(|e| e.to_string())?
                }
            };
            let mut send = conn.open_uni().await.map_err(|e| e.to_string())?;
            let h_bytes = header.as_bytes();
            let h_len = (h_bytes.len() as u32).to_be_bytes();
            send.write_all(b"P2PB").await.map_err(|e| e.to_string())?;
            send.write_all(&h_len).await.map_err(|e| e.to_string())?;
            send.write_all(h_bytes).await.map_err(|e| e.to_string())?;
            if !fpath.trim().is_empty() {
                let mut f = tokio::fs::File::open(fpath.trim()).await.map_err(|e| e.to_string())?;
                tokio::io::copy(&mut f, &mut send).await.map_err(|e| e.to_string())?;
            }
            send.finish().map_err(|e| e.to_string())?;
            let _ = tokio::time::timeout(std::time::Duration::from_secs(45), send.stopped()).await;
            Ok::<(), String>(())
        }).await
    });
    match send_res {
        Ok(Ok(())) => to_c_string(r#"{"ok":true}"#.to_string()),
        Ok(Err(e)) => to_c_string(serde_json::json!({ "ok": false, "error": e }).to_string()),
        Err(_) => to_c_string(r#"{"ok":false,"error":"stream_timeout"}"#.to_string()),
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

#[no_mangle]
pub extern "C" fn p2p_track_face_and_mask(
    y_ptr: *const u8,
    u_ptr: *const u8,
    v_ptr: *const u8,
    width: i32,
    height: i32,
    y_stride: i32,
    uv_stride: i32,
    uv_pixel_stride: i32,
    sensor_rot: i32,
    is_front: i32,
    out_mask_rgba: *mut u8,
    mask_w: i32,
    mask_h: i32,
) -> *mut c_char {
    if y_ptr.is_null() || u_ptr.is_null() || v_ptr.is_null() || out_mask_rgba.is_null() || width <= 0 || height <= 0 {
        return CString::new("{\"found\":false}").unwrap().into_raw();
    }
    let mw = mask_w.max(32) as usize;
    let mh = mask_h.max(32) as usize;
    let w = width as usize;
    let h = height as usize;
    let ys = y_stride as usize;
    let uvs = uv_stride as usize;
    let uvps = uv_pixel_stride.max(1) as usize;

    let y_slice = unsafe { std::slice::from_raw_parts(y_ptr, ys * h) };
    let u_slice = unsafe { std::slice::from_raw_parts(u_ptr, uvs * (h / 2)) };
    let v_slice = unsafe { std::slice::from_raw_parts(v_ptr, uvs * (h / 2)) };
    let mask_out = unsafe { std::slice::from_raw_parts_mut(out_mask_rgba, mw * mh * 4) };

    let mut lum_grid = vec![128u8; mw * mh];
    let mut skin_grid = vec![0u8; mw * mh];
    let mut min_x = mw;
    let mut max_x = 0usize;
    let mut min_y = mh;
    let mut max_y = 0usize;
    let mut skin_count = 0usize;

    for dy in 0..mh {
        for dx in 0..mw {
            let (nx, ny) = match sensor_rot {
                90 => (dy as f32 / mh as f32, 1.0 - (dx as f32 / mw as f32)),
                270 => (1.0 - (dy as f32 / mh as f32), dx as f32 / mw as f32),
                180 => (1.0 - (dx as f32 / mw as f32), 1.0 - (dy as f32 / mh as f32)),
                _ => (dx as f32 / mw as f32, dy as f32 / mh as f32),
            };
            let sx = ((nx * (w as f32 - 1.0)) as usize).min(w - 1);
            let sy = ((ny * (h as f32 - 1.0)) as usize).min(h - 1);
            let y_val = y_slice[sy * ys + sx];
            let uv_idx = (sy / 2) * uvs + (sx / 2) * uvps;
            let cb = u_slice.get(uv_idx).copied().unwrap_or(128);
            let cr = v_slice.get(uv_idx).copied().unwrap_or(128);

            let out_x = if is_front != 0 { mw - 1 - dx } else { dx };
            let idx = dy * mw + out_x;
            lum_grid[idx] = y_val;

            let is_skin = y_val > 45 && y_val < 245 && (77..=127).contains(&cb) && (133..=173).contains(&cr);
            if is_skin {
                skin_grid[idx] = 255;
                if dy < (mh * 3) / 4 {
                    skin_count += 1;
                    if out_x < min_x { min_x = out_x; }
                    if out_x > max_x { max_x = out_x; }
                    if dy < min_y { min_y = dy; }
                    if dy > max_y { max_y = dy; }
                }
            }
        }
    }

    let found = skin_count > (mw * mh) / 45 && max_x > min_x + 6 && max_y > min_y + 8;
    let (fx, fy, fw, fh) = if found {
        (
            min_x as f32 / mw as f32,
            min_y as f32 / mh as f32,
            (max_x - min_x) as f32 / mw as f32,
            (max_y - min_y) as f32 / mh as f32,
        )
    } else {
        (0.32, 0.22, 0.36, 0.34)
    };

    // Detect Left & Right Eye pupils inside upper half of face box
    let mut lex = fx + fw * 0.32;
    let mut ley = fy + fh * 0.38;
    let mut rex = fx + fw * 0.68;
    let mut rey = fy + fh * 0.38;
    if found {
        let x0 = (min_x + (max_x - min_x) / 6).min(mw - 1);
        let xm = ((min_x + max_x) / 2).min(mw - 1);
        let x1 = (max_x.saturating_sub((max_x - min_x) / 6)).min(mw - 1);
        let y0 = (min_y + (max_y - min_y) / 5).min(mh - 1);
        let y1 = (min_y + ((max_y - min_y) * 55) / 100).min(mh - 1);

        let mut best_l = 255u8;
        for yy in y0..=y1 {
            for xx in x0..=xm {
                let l = lum_grid[yy * mw + xx];
                if l < best_l {
                    best_l = l;
                    lex = xx as f32 / mw as f32;
                    ley = yy as f32 / mh as f32;
                }
            }
        }
        let mut best_r = 255u8;
        for yy in y0..=y1 {
            for xx in xm..=x1 {
                let l = lum_grid[yy * mw + xx];
                if l < best_r {
                    best_r = l;
                    rex = xx as f32 / mw as f32;
                    rey = yy as f32 / mh as f32;
                }
            }
        }
    }

    // Build smooth Person + Torso foreground alpha mask for Portrait Bokeh & Backgrounds
    let cx = fx + fw * 0.5;
    let head_cy = fy + fh * 0.5;
    let torso_cy = (fy + fh * 1.45).min(0.95);
    for dy in 0..mh {
        let ny = dy as f32 / mh as f32;
        for dx in 0..mw {
            let nx = dx as f32 / mw as f32;
            let idx = dy * mw + dx;
            let d_head = (((nx - cx) / (fw * 0.68)).powi(2) + ((ny - head_cy) / (fh * 0.66)).powi(2)).sqrt();
            let d_torso = (((nx - cx) / (fw * 1.25)).powi(2) + ((ny - torso_cy) / (fh * 1.15)).powi(2)).sqrt();
            let d = d_head.min(d_torso);
            let mut alpha = if d < 0.82 {
                255.0
            } else if d < 1.12 {
                (1.12 - d) / 0.30 * 255.0
            } else {
                0.0
            };
            if skin_grid[idx] > 0 && d < 1.35 {
                alpha = alpha.max(230.0);
            }
            let p = idx * 4;
            mask_out[p] = 255;
            mask_out[p + 1] = 255;
            mask_out[p + 2] = 255;
            mask_out[p + 3] = alpha.clamp(0.0, 255.0) as u8;
        }
    }

    let json = format!(
        "{{\"found\":{},\"fx\":{:.4},\"fy\":{:.4},\"fw\":{:.4},\"fh\":{:.4},\"lex\":{:.4},\"ley\":{:.4},\"rex\":{:.4},\"rey\":{:.4}}}",
        found, fx, fy, fw, fh, lex, ley, rex, rey
    );
    CString::new(json).unwrap().into_raw()
}
