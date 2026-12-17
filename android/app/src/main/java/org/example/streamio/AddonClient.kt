package org.example.streamio

import java.net.URI
import javax.net.ssl.HttpsURLConnection
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject

internal class AddonClient : CatalogSource {
    override suspend fun catalogs(manifest: URI): List<Catalog> {
        val array = read(manifest).getJSONArray("catalogs")
        return (0 until array.length()).map {
            val item = array.getJSONObject(it)
            val id = item.getString("id")
            Catalog(item.getString("type"), id, item.optString("name", id))
        }
    }

    override suspend fun titles(manifest: URI, catalog: Catalog): List<Title> {
        val url = SourcePolicy.endpoint(manifest, "catalog", catalog.type, catalog.id)
        val array = read(url).getJSONArray("metas")
        return (0 until array.length()).map {
            val item = array.getJSONObject(it)
            Title(item.getString("type"), item.getString("id"), item.getString("name"))
        }.distinctBy { it.type to it.id }
    }

    override suspend fun streams(manifest: URI, title: Title): List<Playable> {
        val url = SourcePolicy.endpoint(manifest, "stream", title.type, title.id)
        val array = read(url).getJSONArray("streams")
        return (0 until array.length()).mapNotNull {
            val item = array.getJSONObject(it)
            if (item.has("infoHash")) return@mapNotNull null
            val uri = SourcePolicy.publicHttps(item.optString("url")) ?: return@mapNotNull null
            Playable(item.optString("title", item.optString("name", "HTTPS")), uri)
        }
    }

    private suspend fun read(url: URI): JSONObject = withContext(Dispatchers.IO) {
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
