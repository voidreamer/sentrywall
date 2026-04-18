use std::collections::{HashMap, VecDeque};
use std::hash::Hash;

/// Bounded cache with FIFO insertion-order eviction.
///
/// Simpler than LRU and avoids the thundering herd caused by clearing the
/// whole map once it's full. Suitable for caches where lookups are cheap on
/// miss (local GeoIP file, DNS reverse lookups in the background).
pub struct BoundedCache<K, V> {
    map: HashMap<K, V>,
    order: VecDeque<K>,
    capacity: usize,
}

impl<K: Eq + Hash + Clone, V: Clone> BoundedCache<K, V> {
    pub fn new(capacity: usize) -> Self {
        Self {
            map: HashMap::with_capacity(capacity),
            order: VecDeque::with_capacity(capacity),
            capacity,
        }
    }

    pub fn get(&self, key: &K) -> Option<V> {
        self.map.get(key).cloned()
    }

    pub fn insert(&mut self, key: K, value: V) {
        if self.map.insert(key.clone(), value).is_none() {
            self.order.push_back(key);
            while self.order.len() > self.capacity {
                if let Some(old) = self.order.pop_front() {
                    self.map.remove(&old);
                }
            }
        }
    }

    pub fn len(&self) -> usize {
        self.map.len()
    }

    pub fn is_empty(&self) -> bool {
        self.map.is_empty()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn evicts_oldest_at_capacity() {
        let mut cache: BoundedCache<u32, String> = BoundedCache::new(3);
        cache.insert(1, "a".into());
        cache.insert(2, "b".into());
        cache.insert(3, "c".into());
        cache.insert(4, "d".into());

        assert_eq!(cache.len(), 3);
        assert!(
            cache.get(&1).is_none(),
            "oldest key should have been evicted"
        );
        assert_eq!(cache.get(&4).as_deref(), Some("d"));
    }

    #[test]
    fn reinsert_does_not_duplicate() {
        let mut cache: BoundedCache<u32, String> = BoundedCache::new(3);
        cache.insert(1, "a".into());
        cache.insert(1, "aa".into());
        assert_eq!(cache.len(), 1);
        assert_eq!(cache.get(&1).as_deref(), Some("aa"));
    }

    #[test]
    fn stays_below_capacity_under_load() {
        let mut cache: BoundedCache<u32, ()> = BoundedCache::new(100);
        for i in 0..10_000 {
            cache.insert(i, ());
        }
        assert_eq!(cache.len(), 100);
    }
}
