package org.example.streamio

import java.net.URI
import java.net.URLEncoder

object SourcePolicy {
    fun publicHttps(value: String): URI? = runCatching { URI(value) }.getOrNull()?.takeIf {
        val host = it.host?.lowercase() ?: return@takeIf false
        it.scheme == "https" && it.userInfo == null && (it.port == -1 || it.port == 443) &&
            host.contains('.') && !host.contains(':') && !host.endsWith(".local") &&
            !host.endsWith(".localhost") && !host.endsWith(".internal") &&
            !host.substringAfterLast('.').all(Char::isDigit)
    }
    fun endpoint(manifest: URI, vararg segments: String): URI {
        val base = manifest.toASCIIString().substringBefore('?').substringBefore('#').substringBeforeLast('/')
        val path = segments.joinToString("/") { URLEncoder.encode(it, "UTF-8").replace("+", "%20") }
        return URI("$base/$path.json")
    }
}
