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
    var playing by remember { mutableStateOf<URI?>(null) }
    val scope = rememberCoroutineScope()
    val browser = remember(scope) { CatalogBrowser(scope, AddonClient()) }
    val view by browser.state.collectAsState()
    val busy = view.status == BrowseStatus.Loading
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
            Button(enabled = !busy && address.isNotBlank(), onClick = { browser.connect(address) }) {
                Text(stringResource(R.string.connect))
            }
        }
        if (busy) item { LinearProgressIndicator(Modifier.fillMaxWidth()) }
        if (view.status == BrowseStatus.Failed) item {
            Text(stringResource(R.string.source_error), color = MaterialTheme.colorScheme.error)
        }
        items(view.catalogs) { catalog ->
            OutlinedButton(enabled = !busy, onClick = { browser.open(catalog) }, modifier = Modifier.fillMaxWidth()) {
                Text(catalog.name)
            }
        }
        items(view.titles) { title ->
            TextButton(onClick = { browser.select(title) }) { Text(title.name) }
        }
        if (view.status == BrowseStatus.Series) item { Text(stringResource(R.string.episodes_pending)) }
        if (view.status == BrowseStatus.NoStreams) item { Text(stringResource(R.string.no_streams)) }
        items(view.streams) { stream ->
            Button(onClick = {
                if (stream in browser.state.value.streams) playing = stream.uri
            }, modifier = Modifier.fillMaxWidth()) { Text(stream.name) }
        }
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
