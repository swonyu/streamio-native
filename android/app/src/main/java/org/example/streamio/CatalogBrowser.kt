package org.example.streamio

import java.net.URI
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

internal interface CatalogSource {
    suspend fun catalogs(manifest: URI): List<Catalog>
    suspend fun titles(manifest: URI, catalog: Catalog): List<Title>
    suspend fun streams(manifest: URI, title: Title): List<Playable>
}

internal enum class BrowseStatus { Ready, Loading, Failed, Series, NoStreams }

internal data class BrowseState(
    val manifest: URI? = null,
    val catalogs: List<Catalog> = emptyList(),
    val titles: List<Title> = emptyList(),
    val streams: List<Playable> = emptyList(),
    val status: BrowseStatus = BrowseStatus.Ready
)

internal class CatalogBrowser(private val scope: CoroutineScope, private val source: CatalogSource) {
    private val current = MutableStateFlow(BrowseState())
    val state = current.asStateFlow()
    private var pending: Job? = null

    fun connect(address: String) = request(BrowseState()) {
        val manifest = SourcePolicy.publicHttps(address.trim()) ?: error("Invalid address")
        require(manifest.path.endsWith("/manifest.json") && manifest.query == null && manifest.fragment == null)
        BrowseState(manifest, source.catalogs(manifest))
    }

    fun open(catalog: Catalog) {
        val view = current.value
        val root = view.manifest ?: return
        if (catalog !in view.catalogs) return
        val base = BrowseState(root, view.catalogs)
        request(base) { base.copy(titles = source.titles(root, catalog)) }
    }

    fun select(title: Title) {
        val view = current.value
        val root = view.manifest ?: return
        if (title !in view.titles) return
        val base = BrowseState(root, view.catalogs, view.titles)
        if (title.type == "series") {
            pending?.cancel()
            current.value = base.copy(status = BrowseStatus.Series)
            return
        }
        request(base) {
            val streams = source.streams(root, title)
            if (streams.isEmpty()) base.copy(status = BrowseStatus.NoStreams)
            else base.copy(streams = streams)
        }
    }

    private fun request(base: BrowseState, load: suspend () -> BrowseState) {
        pending?.cancel()
        current.value = base.copy(status = BrowseStatus.Loading)
        pending = scope.launch {
            val result = try {
                load()
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                base.copy(status = BrowseStatus.Failed)
            }
            // A provider can finish after another selection cancelled this request.
            if (isActive) current.value = result
        }
    }
}
