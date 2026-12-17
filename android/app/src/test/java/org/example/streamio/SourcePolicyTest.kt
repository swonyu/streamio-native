package org.example.streamio
import org.junit.Assert.*
import org.junit.Test
import java.net.URI
class SourcePolicyTest {
    @Test fun rejectsInsecureAndLocalURLs() {
        listOf("http://example.com", "https://127.0.0.1", "https://[::1]", "https://server.local", "https://user:pass@example.com").forEach { assertNull(SourcePolicy.publicHttps(it)) }
        assertNotNull(SourcePolicy.publicHttps("https://media.example.com/movie.m3u8"))
    }
    @Test fun encodesEachPathSegment() {
        assertEquals("https://example.com/stream/series/show%3A1%3A2.json", SourcePolicy.endpoint(URI("https://example.com/manifest.json"), "stream", "series", "show:1:2").toString())
    }
}
