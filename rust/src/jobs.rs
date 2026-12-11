use std::collections::HashMap;
use std::sync::atomic::{AtomicI32, Ordering};
use std::sync::{Arc, Mutex, OnceLock};

static CANCEL_TOKENS: OnceLock<Mutex<HashMap<String, Arc<AtomicI32>>>> = OnceLock::new();

fn tokens_map() -> &'static Mutex<HashMap<String, Arc<AtomicI32>>> {
    CANCEL_TOKENS.get_or_init(|| Mutex::new(HashMap::new()))
}

pub fn register_job(job_id: &str) -> Arc<AtomicI32> {
    let token = Arc::new(AtomicI32::new(0));
    if !job_id.is_empty() {
        if let Ok(mut map) = tokens_map().lock() {
            map.insert(job_id.to_string(), token.clone());
        }
    }
    token
}

pub fn unregister_job(job_id: &str) {
    if !job_id.is_empty() {
        if let Ok(mut map) = tokens_map().lock() {
            map.remove(job_id);
        }
    }
}

pub fn cancel_job_by_id(job_id: &str) -> bool {
    if let Ok(map) = tokens_map().lock() {
        if let Some(token) = map.get(job_id) {
            token.store(1, Ordering::SeqCst);
            return true;
        }
    }
    false
}
