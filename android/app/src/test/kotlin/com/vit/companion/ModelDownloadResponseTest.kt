package com.vit.companion

import org.junit.Assert.*
import org.junit.Test

class ModelDownloadResponseTest {
    @Test fun ignoredRangeRestartsRatherThanAppending() {
        assertEquals(0L, ModelDownloadResponse.resumeOffset(200, null, 50, 100))
    }
    @Test fun validPinnedRangeResumesAtExactOffset() {
        assertEquals(50L, ModelDownloadResponse.resumeOffset(206, "bytes 50-99/100", 50, 100))
    }
    @Test fun invalidRangeCannotCorruptPartialFile() {
        for (range in listOf(null, "bytes 0-99/100", "bytes 50-99/101", "bytes 50-100/100", "bytes 50-40/100", "bytes 50-99/*")) {
            assertThrows(IllegalStateException::class.java) {
                ModelDownloadResponse.resumeOffset(206, range, 50, 100)
            }
        }
    }
    @Test fun denialAndErrorPagesAreNeverAcceptedAsModelBytes() {
        for (status in listOf(401, 403, 404, 429, 500)) {
            assertThrows(IllegalStateException::class.java) {
                ModelDownloadResponse.resumeOffset(status, null, 0, 100)
            }
        }
    }
}
