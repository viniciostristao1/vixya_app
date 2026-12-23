package com.vinyapps.vixya_app

import android.app.Activity
import android.content.Intent
import android.media.MediaExtractor
import android.media.MediaFormat
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.concurrent.thread

/**
 * O que o Flutter não faz sozinho: escolher mídia sem copiar (a galeria devolve um endereço
 * content://, lido no lugar), receber o "Compartilhar" de outros apps e manter a tela acesa.
 * O android/ não é versionado: `nativo/preparar_android.sh` o gera e põe este arquivo nele.
 */
class MainActivity : FlutterActivity() {
    private lateinit var canal: MethodChannel
    private var escolha: MethodChannel.Result? = null
    private var recebidos = listOf<Map<String, String>>()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (savedInstanceState == null) receber(intent) // recriada pelo sistema: já foi recebido antes
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        receber(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        canal = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "vixya/celular")
        canal.setMethodCallHandler { c, r ->
            when (c.method) {
                "recebidos" -> {
                    r.success(recebidos)
                    recebidos = listOf()
                }
                "escolher" -> escolher(c, r)
                "copiar" -> copiar(c, r)
                "somDe" -> somDe(Uri.parse(c.arguments as String), r)
                "telaAcesa" -> {
                    val f = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                    if (c.arguments == true) window.addFlags(f) else window.clearFlags(f)
                    r.success(null)
                }
                else -> r.notImplemented()
            }
        }
    }

    private fun receber(i: Intent) {
        val compartilhado = i.action == Intent.ACTION_SEND || i.action == Intent.ACTION_SEND_MULTIPLE
        val repetido = i.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (!compartilhado || repetido) return
        recebidos = enderecos(i).map(::descrever)
        if (::canal.isInitialized) canal.invokeMethod("chegou", null)
    }

    private fun escolher(c: MethodCall, r: MethodChannel.Result) {
        escolha?.success(null) // uma escolha por vez: a anterior não vai mais voltar
        escolha = r
        val tipo = c.argument<String>("tipo")
        val varios = c.argument<Boolean>("varios") == true
        val i = if (Build.VERSION.SDK_INT >= 33 && c.argument<Boolean>("arquivos") != true) {
            Intent(MediaStore.ACTION_PICK_IMAGES).setType(tipo).apply {
                if (varios) putExtra(MediaStore.EXTRA_PICK_IMAGES_MAX, 20)
            }
        } else {
            Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType(tipo)
                .putExtra(Intent.EXTRA_ALLOW_MULTIPLE, varios)
        }
        startActivityForResult(i, ESCOLHER)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != ESCOLHER) return
        val uris = if (resultCode == Activity.RESULT_OK && data != null) enderecos(data) else listOf()
        // acesso que sobrevive a fechar o app: é o que deixa continuar um corte outro dia
        uris.forEach {
            runCatching { contentResolver.takePersistableUriPermission(it, Intent.FLAG_GRANT_READ_URI_PERMISSION) }
        }
        escolha?.success(uris.map(::descrever))
        escolha = null
    }

    private fun enderecos(i: Intent): List<Uri> {
        val varios = i.clipData?.let { c -> (0 until c.itemCount).mapNotNull { c.getItemAt(it).uri } }
        return if (varios.isNullOrEmpty()) listOfNotNull(i.data) else varios
    }

    private fun descrever(u: Uri): Map<String, String> {
        val nome = runCatching {
            contentResolver.query(u, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use {
                if (it.moveToFirst()) it.getString(0) else null
            }
        }.getOrNull()
        val tipo = runCatching { contentResolver.getType(u) }.getOrNull()
        return mapOf("uri" to "$u", "nome" to (nome ?: u.lastPathSegment ?: "video"), "tipo" to (tipo ?: ""))
    }

    private fun copiar(c: MethodCall, r: MethodChannel.Result) = thread {
        val feito = runCatching {
            val destino = File(c.argument<String>("destino")!!)
            destino.parentFile?.mkdirs()
            contentResolver.openInputStream(Uri.parse(c.argument<String>("uri")))!!.use { de ->
                destino.outputStream().use { de.copyTo(it) }
            }
        }
        runOnUiThread { feito.fold({ r.success(null) }, { r.error("copiar", it.message, null) }) }
    }

    private fun somDe(u: Uri, r: MethodChannel.Result) = thread {
        val x = MediaExtractor()
        val som = runCatching {
            x.setDataSource(this, u, null)
            (0 until x.trackCount).mapNotNull { x.getTrackFormat(it).getString(MediaFormat.KEY_MIME) }
                .firstOrNull { it.startsWith("audio/") }
        }.getOrNull()
        x.release()
        runOnUiThread { r.success(som) }
    }

    private companion object {
        const val ESCOLHER = 4301
    }
}
