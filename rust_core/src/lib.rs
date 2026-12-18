use base64::{engine::general_purpose::STANDARD as B64, Engine as _};
use chacha20poly1305::{
    aead::{Aead, KeyInit, OsRng},
    ChaCha20Poly1305, Nonce,
};
use rand::RngCore;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::ffi::{CStr, CString};
use std::os::raw::c_char;
use x25519_dalek::{PublicKey, StaticSecret};

#[derive(Serialize, Deserialize)]
struct IdentityBundle {
    node_id: String,
    public_key_b64: String,
    secret_key_b64: String,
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

#[no_mangle]
pub extern "C" fn p2p_generate_identity() -> *mut c_char {
    let secret = StaticSecret::random_from_rng(OsRng);
    let public = PublicKey::from(&secret);
    let mut hasher = Sha256::new();
    hasher.update(public.as_bytes());
    let digest = hasher.finalize();
    let hex_id: String = digest[..6].iter().map(|b| format!("{:02X}", b)).collect();
    let formatted_id = format!("{}-{}-{}", &hex_id[0..4], &hex_id[4..8], &hex_id[8..12]);

    let bundle = IdentityBundle {
        node_id: formatted_id,
        public_key_b64: B64.encode(public.as_bytes()),
        secret_key_b64: B64.encode(secret.to_bytes()),
    };
    to_c_string(serde_json::to_string(&bundle).unwrap_or_else(|_| "{}".to_string()))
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
