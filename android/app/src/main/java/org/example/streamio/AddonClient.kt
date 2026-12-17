package org.example.streamio

import java.net.URI
import javax.net.ssl.HttpsURLConnection
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject

class AddonClient {
    suspend fun read(url: URI): JSONObject = withContext(Dispatchers.IO) {
        require(SourcePolicy.publicHttps(url.toString()) != null) { "Public HTTPS required" }
        val connection = url.toURL().openConnection() as HttpsURLConnection
        connection.instanceFollowRedirects = false
        connection.connectTimeout = 20_000; connection.readTimeout = 20_000
        connection.setRequestProperty("Accept", "application/json")
        try {
            check(connection.responseCode == 200) { "Source unavailable" }
            check(connection.contentLengthLong <= 2_000_000) { "Response too large" }
            val output = java.io.ByteArrayOutputStream()
            connection.inputStream.use { stream ->
                val buffer = ByteArray(8192)
                while (true) {
                    val count = stream.read(buffer); if (count < 0) break
                    check(output.size() + count <= 2_000_000) { "Response too large" }
                    output.write(buffer, 0, count)
                }
            }
            JSONObject(output.toString("UTF-8"))
        } finally { connection.disconnect() }
    }
}
data class Catalog(val type: String, val id: String, val name: String)
data class Title(val type: String, val id: String, val name: String)
data class Playable(val name: String, val uri: URI)
