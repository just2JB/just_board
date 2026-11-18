package com.just2jb.just_board

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.speech.RecognizerIntent
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    /// 말로 일정 추가: 받아 적기 창이 닫히면 돌려줄 곳
    private var voiceResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // 켤 때 받은 새 버전 설치 (lib/app/updater.dart)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "just_board/update")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "updateDir" -> {
                        val dir = File(cacheDir, "updates")
                        dir.mkdirs()
                        result.success(dir.path)
                    }
                    "install" -> {
                        val file = File(call.argument<String>("path")!!)
                        val uri = FileProvider.getUriForFile(this, "$packageName.updates", file)
                        val intent = Intent(Intent.ACTION_VIEW)
                            .setDataAndType(uri, "application/vnd.android.package-archive")
                            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        // 말로 일정 추가 (lib/app/voice.dart): 폰에 있는 구글 받아 적기 창을 띄운다.
        // 마이크 권한은 그 창이 갖고 있어서 앱에는 필요 없다.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "just_board/voice")
            .setMethodCallHandler { call, result ->
                if (call.method != "listen") return@setMethodCallHandler result.notImplemented()
                voiceResult?.success(null)
                val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
                    .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                    .putExtra(RecognizerIntent.EXTRA_LANGUAGE, "ko-KR")
                    .putExtra(RecognizerIntent.EXTRA_PROMPT, call.argument<String>("prompt") ?: "일정을 말해줘")
                try {
                    voiceResult = result
                    startActivityForResult(intent, VOICE_REQUEST)
                } catch (e: ActivityNotFoundException) {
                    voiceResult = null
                    result.error("unavailable", "이 폰에는 받아 적기 기능이 없어", null)
                }
            }
    }

    @Deprecated("FlutterActivity가 아직 이 방식으로 결과를 받는다")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != VOICE_REQUEST) return super.onActivityResult(requestCode, resultCode, data)
        val text = if (resultCode == Activity.RESULT_OK) {
            data?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)?.firstOrNull()
        } else null
        voiceResult?.success(text)
        voiceResult = null
    }

    companion object {
        private const val VOICE_REQUEST = 7301
    }
}
