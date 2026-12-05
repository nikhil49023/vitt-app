package com.vit.companion

/** Validate server ranges before appending to a verified, pinned download. */
internal object ModelDownloadResponse {
    fun resumeOffset(status: Int, contentRange: String?, offset: Long, expectedSize: Long): Long {
        if (status == 200) return 0 // Server ignored Range: replace the partial, never append.
        check(status == 206) { "Model host returned HTTP $status. Retry later or choose another model." }
        val range = Regex("bytes (\\d+)-(\\d+)/(\\d+)").matchEntire(contentRange.orEmpty())
            ?: error("Invalid download resume response. Cancel and retry the download.")
        val (start, end, size) = range.destructured
        check(start.toLong() == offset && size.toLong() == expectedSize &&
            end.toLong() >= offset && end.toLong() < expectedSize) {
            "Invalid download resume response. Cancel and retry the download."
        }
        return offset
    }
}
