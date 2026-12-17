package org.example.streamio

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.media3.common.MediaItem
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.ui.PlayerView
import kotlinx.coroutines.launch
import java.net.URI

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent {
            MaterialTheme(colorScheme = darkColorScheme(primary = Color(0xFF56DFC0), background = Color(0xFF071018))) {
                Surface(Modifier.fillMaxSize()) { StreamioScreen() }
            }
        }
    }
}

@Composable private fun StreamioScreen() {
    var address by rememberSaveable { mutableStateOf("") }
    var source by remember { mutableStateOf<URI?>(null) }
    var catalogs by remember { mutableStateOf(emptyList<Catalog>()) }
    var titles by remember { mutableStateOf(emptyList<Title>()) }
    var streams by remember { mutableStateOf(emptyList<Playable>()) }
    var selected by remember { mutableStateOf<Title?>(null) }
    var playing by remember { mutableStateOf<URI?>(null) }
    var busy by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val client = remember { AddonClient() }
    val genericError = stringResource(R.string.source_error)
    if (playing != null) {
        Column { TextButton(onClick = { playing = null }) { Text(stringResource(R.string.done)) }; NativePlayer(playing!!) }
        return
    }
    LazyColumn(Modifier.fillMaxSize().safeDrawingPadding(), contentPadding = PaddingValues(20.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
        item { Text(stringResource(R.string.app_name), style = MaterialTheme.typography.headlineLarge) }
        item {
            Card(shape = RoundedCornerShape(24.dp)) {
                Column(Modifier.padding(24.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Text(stringResource(R.string.headline), style = MaterialTheme.typography.headlineMedium)
                    Text(stringResource(R.string.source_notice))
                }
            }
        }
        item {
            OutlinedTextField(address, onValueChange = { address = it }, modifier = Modifier.fillMaxWidth(), enabled = !busy,
                label = { Text(stringResource(R.string.source_address)) }, singleLine = true)
            Button(enabled = !busy && address.isNotBlank(), onClick = {
                scope.launch {
                    busy = true; failed = false; catalogs = emptyList(); titles = emptyList(); streams = emptyList(); selected = null; source = null
                    try {
                        val uri = SourcePolicy.publicHttps(address.trim()) ?: error("Invalid address")
                        require(uri.path.endsWith("/manifest.json") && uri.query == null && uri.fragment == null)
                        val json = client.read(uri); val array = json.getJSONArray("catalogs")
                        catalogs = (0 until array.length()).map { val item = array.getJSONObject(it); Catalog(item.getString("type"), item.getString("id"), item.optString("name", item.getString("id"))) }
                        source = uri
                    } catch (_: Exception) { failed = true } finally { busy = false }
                }
            }) { Text(stringResource(R.string.connect)) }
        }
        if (busy) item { LinearProgressIndicator(Modifier.fillMaxWidth()) }
        if (failed) item { Text(genericError, color = MaterialTheme.colorScheme.error) }
        items(catalogs) { catalog ->
            OutlinedButton(enabled = !busy, onClick = {
                val root = source ?: return@OutlinedButton
                scope.launch {
                    busy = true; failed = false; titles = emptyList(); streams = emptyList(); selected = null
                    try {
                        val array = client.read(SourcePolicy.endpoint(root, "catalog", catalog.type, catalog.id)).getJSONArray("metas")
                        titles = (0 until array.length()).map { val item = array.getJSONObject(it); Title(item.getString("type"), item.getString("id"), item.getString("name")) }.distinctBy { it.type + ":" + it.id }
                    } catch (_: Exception) { failed = true } finally { busy = false }
                }
            }, modifier = Modifier.fillMaxWidth()) { Text(catalog.name) }
        }
        items(titles) { title ->
            TextButton(enabled = !busy, onClick = {
                selected = title; streams = emptyList()
                val root = source ?: return@TextButton
                if (title.type == "series") return@TextButton
                scope.launch {
                    busy = true; failed = false
                    try {
                        val array = client.read(SourcePolicy.endpoint(root, "stream", title.type, title.id)).getJSONArray("streams")
                        streams = (0 until array.length()).mapNotNull {
                            val item = array.getJSONObject(it)
                            if (item.has("infoHash")) null else SourcePolicy.publicHttps(item.optString("url"))?.let { uri -> Playable(item.optString("title", item.optString("name", "HTTPS")), uri) }
                        }
                    } catch (_: Exception) { failed = true } finally { busy = false }
                }
            }) { Text(title.name) }
        }
        if (selected?.type == "series") item { Text(stringResource(R.string.episodes_pending)) }
        if (selected != null && selected?.type != "series" && streams.isEmpty() && !busy) item { Text(stringResource(R.string.no_streams)) }
        items(streams) { stream -> Button(onClick = { playing = stream.uri }, modifier = Modifier.fillMaxWidth()) { Text(stream.name) } }
        item { Text(stringResource(R.string.preview_notice), style = MaterialTheme.typography.bodySmall) }
    }
}

@Composable private fun NativePlayer(uri: URI) {
    val context = androidx.compose.ui.platform.LocalContext.current
    val lifecycleOwner = LocalLifecycleOwner.current
    val player = remember(uri) { ExoPlayer.Builder(context).build().apply { setMediaItem(MediaItem.fromUri(uri.toString())); prepare(); playWhenReady = true } }
    DisposableEffect(player, lifecycleOwner) {
        val observer = LifecycleEventObserver { _, event -> if (event == Lifecycle.Event.ON_STOP) player.pause() }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose { lifecycleOwner.lifecycle.removeObserver(observer); player.release() }
    }
    AndroidView(factory = { PlayerView(it).apply { this.player = player } }, modifier = Modifier.fillMaxSize())
}
