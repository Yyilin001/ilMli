package com.composeim.client

/** The default is binary. User-entered MB and the presets follow decimal system storage units. */
data class CacheQuota(val bytes: Long = 512L * 1024 * 1024) {
    init { require(bytes in 64_000_000L..50_000_000_000L) }

    internal fun evictions(entries: List<CacheCharge>, clearBefore: Long?): Set<String> {
        var used = entries.sumOf { it.size }
        if (used <= bytes && clearBefore == null) return emptySet()
        val eligible = entries.filterNot { it.busy }.sortedWith(compareBy({ it.lastUsed }, { it.key }))
        return buildSet {
            for (entry in eligible) {
                if (used <= bytes && (clearBefore == null || entry.lastUsed > clearBefore)) break
                add(entry.key)
                used -= entry.size
            }
        }
    }
}

data class CacheCharge(val key: String, val size: Long, val lastUsed: Long, val busy: Boolean = false) {
    init { require(size >= 0) }
}

/** The owner of the external cache holds its own lock through planning and removal. */
data class CacheReview(val quota: CacheQuota, val originals: OriginalUsage, val removeExternal: Set<String>)
