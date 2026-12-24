package com.vinyapps.vixya_app

import android.app.Activity
import android.app.NotificationManager
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.Drawable
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.projection.MediaProjectionConfig
import android.media.projection.MediaProjectionManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import kotlin.concurrent.thread

/**
 * O que o Flutter não faz sozinho: escolher mídia sem copiar (a galeria devolve um endereço
 * content://, lido no lugar), receber o "Compartilhar" de outros apps, manter a tela acesa, gravar a tela de outro
 * app (`Gravador.kt`) e avisar quando um vídeo fica pronto (`Vigia.kt`).
 * O android/ não é versionado: `nativo/preparar_android.sh` o gera e põe este arquivo nele.
 */
class MainActivity : FlutterActivity() {
    private lateinit var canal: MethodChannel
    private var escolha: MethodChannel.Result? = null
    private var recebidos = listOf<Map<String, String>>()
    private var gravacao: MethodChannel.Result? = null
    private var pedidoDeGravar: MethodCall? = null
    private var videoTocado: String? = null // o aviso em que a pessoa tocou

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // o Android fechou esta tela no meio de uma gravação: ela acaba aqui, e chega como um vídeo compartilhado
        Gravador.atual?.let {
            Gravador.aoTerminar = { g -> if (g != null) chegou(listOf(mapOf("uri" to "${g["uri"]}", "nome" to "", "tipo" to "video/mp4"))) }
            it.parar()
        }
        if (savedInstanceState == null) receber(intent) // recriada pelo sistema: já foi recebido antes
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        receber(intent)
    }

    /** Voltou ao Vixya depois de usar o outro app: a gravação acaba aqui. */
    override fun onRestart() {
        super.onRestart()
        Gravador.atual?.parar()
    }

    override fun onStop() {
        super.onStop()
        Gravador.atual?.sumiu()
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
                "chamadas" -> r.success(chamadasLigadas())
                "ajustes" -> {
                    startActivity(if (c.arguments == "app") Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))
                        else Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
                    r.success(null)
                }
                "apps" -> apps(r)
                "gravarTela" -> gravarTela(c, r)
                "vigiar" -> vigiar(c, r)
                "olhando" -> {
                    Vigia.olhando = c.arguments as String
                    getSystemService(NotificationManager::class.java).cancel(Vigia.olhando.hashCode()) // já foi visto
                    r.success(null)
                }
                "videoTocado" -> {
                    r.success(videoTocado)
                    videoTocado = null
                }
                else -> r.notImplemented()
            }
        }
    }

    private fun receber(i: Intent) {
        // aberto pela lista de apps recentes: o Android repete o pedido de antes, que já foi atendido
        if (i.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return
        i.getStringExtra("video")?.let {
            videoTocado = it
            return chegou(listOf())
        }
        if (i.action == Intent.ACTION_SEND || i.action == Intent.ACTION_SEND_MULTIPLE) chegou(enderecos(i).map(::descrever))
    }

    private fun chegou(midias: List<Map<String, String>>) {
        recebidos = midias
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
        if (requestCode == GRAVAR) return comecarGravacao(resultCode, data)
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
            val u = Uri.parse(c.argument<String>("uri"))
            // sem "content:" é um arquivo nosso: a tela que o próprio Vixya gravou
            (if (u.scheme == null) File(u.path!!).inputStream() else contentResolver.openInputStream(u)!!).use { de ->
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

    // ---------------------------------------------------------------- gravar a tela
    /** Os apps que têm ícone na tela inicial, para a pessoa dizer qual o Vixya abre e grava. */
    private fun apps(r: MethodChannel.Result) = thread {
        val lista = packageManager.queryIntentActivities(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER), 0)
            .filter { it.activityInfo.packageName != packageName }
            .distinctBy { it.activityInfo.packageName }
            .map {
                mapOf("nome" to "${it.loadLabel(packageManager)}", "pacote" to it.activityInfo.packageName,
                    "icone" to figura(it.loadIcon(packageManager)))
            }
        runOnUiThread { r.success(lista) }
    }

    private fun figura(d: Drawable): ByteArray {
        val b = Bitmap.createBitmap(96, 96, Bitmap.Config.ARGB_8888)
        d.setBounds(0, 0, 96, 96)
        d.draw(Canvas(b))
        return ByteArrayOutputStream().also { b.compress(Bitmap.CompressFormat.PNG, 100, it) }.toByteArray()
    }

    /** A pessoa ligou o Vixya em Acessibilidade? É o que deixa ouvir durante uma chamada. */
    private fun chamadasLigadas() = Settings.Secure.getString(contentResolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES)
        .orEmpty().split(':').any { it.startsWith("$packageName/") }

    private fun gravarTela(c: MethodCall, r: MethodChannel.Result) {
        val naGaleria = c.argument<String>("destino") == null
        // direto na galeria e com o som do aparelho, só do Android 10 em diante
        if (Gravador.atual != null || (naGaleria && Build.VERSION.SDK_INT < 29)) return r.error("gravar", "agora não dá", null)
        gravacao?.success(null)
        gravacao = r
        pedidoDeGravar = c
        Avisos.canais(this, c.argument("canalAndando")!!, c.argument("canalPronto")!!)
        val m = getSystemService(MediaProjectionManager::class.java)
        // a tela toda, sem a pergunta "um app ou a tela inteira?": quem abre o app certo é o Vixya
        val i = if (Build.VERSION.SDK_INT >= 34) {
            m.createScreenCaptureIntent(MediaProjectionConfig.createConfigForDefaultDisplay())
        } else {
            m.createScreenCaptureIntent()
        }
        startActivityForResult(i, GRAVAR)
    }

    private fun comecarGravacao(resultCode: Int, permissao: Intent?) {
        val c = pedidoDeGravar
        if (resultCode != Activity.RESULT_OK || permissao == null || c == null) { // a pessoa não deixou
            gravacao?.success(null)
            gravacao = null
            return
        }
        Gravador.aoComecar = {
            val app = packageManager.getLaunchIntentForPackage(c.argument<String>("pacote") ?: "")
            // sem CLEAR_TASK: o app volta do jeito que a pessoa deixou
            if (app != null) startActivity(app) else moveTaskToBack(true)
        }
        Gravador.aoTerminar = { g ->
            if (g != null) gravacao?.success(g) else gravacao?.error("gravar", "sem vídeo", null)
            gravacao = null
        }
        val (l, a) = if (Build.VERSION.SDK_INT >= 30) {
            windowManager.maximumWindowMetrics.bounds.let { it.width() to it.height() }
        } else {
            @Suppress("DEPRECATION")
            android.util.DisplayMetrics().also { windowManager.defaultDisplay.getRealMetrics(it) }.let { it.widthPixels to it.heightPixels }
        }
        val s = Intent(this, Gravador::class.java).putExtra("codigo", resultCode).putExtra("permissao", permissao)
            .putExtra("destino", c.argument<String>("destino")).putExtra("titulo", c.argument<String>("titulo"))
            .putExtra("texto", c.argument<String>("texto")).putExtra("som", c.argument<Boolean>("som") == true)
            .putExtra("l", l).putExtra("a", a)
            .putExtra("dpi", resources.configuration.densityDpi)
        if (Build.VERSION.SDK_INT >= 26) startForegroundService(s) else startService(s)
    }

    // ---------------------------------------------------------------- avisar quando ficar pronto
    /** Começa a vigiar um vídeo, se já não vigia. Responde se a pessoa deixa o Vixya avisar. */
    private fun vigiar(c: MethodCall, r: MethodChannel.Result) {
        val id = c.argument<String>("id")!!
        if (!Vigia.vigia(id)) {
            Avisos.canais(this, c.argument("canalAndando")!!, c.argument("canalPronto")!!)
            val p = "android.permission.POST_NOTIFICATIONS"
            if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission(p) != PackageManager.PERMISSION_GRANTED) {
                requestPermissions(arrayOf(p), AVISAR) // recusou: o vídeo sai igual, só não avisa
            }
            val textos = Bundle().apply { c.argument<Map<String, String>>("textos")!!.forEach { (k, v) -> putString(k, v) } }
            val s = Intent(this, Vigia::class.java).putExtra("id", id).putExtra("textos", textos)
            for (k in listOf("url", "token", "espera")) s.putExtra(k, c.argument<String>(k))
            runCatching { if (Build.VERSION.SDK_INT >= 26) startForegroundService(s) else startService(s) }
        }
        r.success(getSystemService(NotificationManager::class.java).areNotificationsEnabled())
    }

    private companion object {
        const val ESCOLHER = 4301
        const val GRAVAR = 4302
        const val AVISAR = 4303
    }
}
