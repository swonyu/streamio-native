package org.example.streamio

import java.net.URI
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import kotlinx.coroutines.yield
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class CatalogBrowserTest {
    private val catalog = Catalog("movie", "sample", "Sample")
    private val movie = Title("movie", "first", "First")
    private val other = Title("movie", "second", "Second")
    private val series = Title("series", "show", "Show")
    private val playable = Playable("Second", URI("https://media.example.com/second.mp4"))

    private suspend fun CoroutineScope.browse(load: suspend (Title) -> List<Playable>): CatalogBrowser {
        val browser = CatalogBrowser(this, object : CatalogSource {
            override suspend fun catalogs(manifest: URI) = listOf(catalog)
            override suspend fun titles(manifest: URI, catalog: Catalog) = listOf(movie, other, series)
            override suspend fun streams(manifest: URI, title: Title) = load(title)
        })
        browser.connect("https://media.example.com/manifest.json")
        yield()
        browser.open(catalog)
        yield()
        return browser
    }

    @Test fun failureSeriesAndSuccessfulEmptyLookupAreDistinct() = runBlocking {
        val browser = browse { if (it == movie) error("offline") else emptyList() }
        browser.select(movie)
        assertEquals(BrowseStatus.Loading, browser.state.value.status)
        yield()
        assertEquals(BrowseStatus.Failed, browser.state.value.status)
        browser.select(series)
        assertEquals(BrowseStatus.Series, browser.state.value.status)
        browser.select(other)
        yield()
        assertEquals(BrowseStatus.NoStreams, browser.state.value.status)
    }

    @Test fun reconnectRetiresPriorTitlesAndTheirPendingLookups() = runBlocking {
        val late = CompletableDeferred<List<Playable>>()
        val browser = browse { withContext(NonCancellable) { late.await() } }
        browser.select(movie)
        yield()
        browser.connect("https://library.example.com/manifest.json")
        yield()
        browser.select(series)
        late.complete(listOf(playable))
        yield()
        assertEquals(BrowseState(URI("https://library.example.com/manifest.json"), listOf(catalog)), browser.state.value)
    }

    @Test fun delayedFailureCannotReplaceANewerPlayableMovie() = runBlocking {
        val late = CompletableDeferred<List<Playable>>()
        val browser = browse { if (it == movie) withContext(NonCancellable) { late.await() } else listOf(playable) }
        browser.select(movie)
        yield()
        browser.select(other)
        yield()
        late.completeExceptionally(IllegalStateException("previous request"))
        yield()
        assertEquals(BrowseStatus.Ready, browser.state.value.status)
        assertEquals(listOf(playable), browser.state.value.streams)
    }

    @Test fun delayedSuccessCannotReviveAStreamAfterChangingToASeries() = runBlocking {
        val late = CompletableDeferred<List<Playable>>()
        val browser = browse { withContext(NonCancellable) { late.await() } }
        browser.select(movie)
        yield()
        browser.select(series)
        late.complete(listOf(playable))
        yield()
        assertEquals(BrowseStatus.Series, browser.state.value.status)
        assertTrue(browser.state.value.streams.isEmpty())
    }
}
