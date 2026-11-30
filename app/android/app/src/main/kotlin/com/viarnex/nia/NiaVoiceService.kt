package com.viarnex.nia

import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer

/**
 * Hands-free mode: keeps listening and wakes up when a sentence starts with "Nia" / "Hey Nia".
 * The rest of the sentence ("call mom", "open WhatsApp") is handed to the app as a command.
 */
class NiaVoiceService : Service(), RecognitionListener {

    companion object {
        const val EXTRA_COMMAND = "nia_command"
        private const val FG_ID = 4202
        @Volatile var running = false
            private set

        private val WAKE = Regex("""^\s*(hey\s+|ok\s+|okay\s+|hi\s+)?(nia|nea|nya|niya|naya|neea|nyah)\b[\s,.!:]*(.*)$""", RegexOption.IGNORE_CASE)

        fun start(context: Context) {
            val i = Intent(context, NiaVoiceService::class.java)
            if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(i) else context.startService(i)
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, NiaVoiceService::class.java))
        }
    }

    private val main = Handler(Looper.getMainLooper())
    private var recognizer: SpeechRecognizer? = null
    private var awaitingCommand = false // heard "Nia" alone; next sentence is the command

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val n = Notifier.voiceNotification(this)
        if (Build.VERSION.SDK_INT >= 30) {
            startForeground(FG_ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE)
        } else {
            startForeground(FG_ID, n)
        }
        if (!running) {
            running = true
            if (!SpeechRecognizer.isRecognitionAvailable(this)) { stopSelf(); return START_NOT_STICKY }
            recognizer = SpeechRecognizer.createSpeechRecognizer(this).also { it.setRecognitionListener(this) }
            listen()
        }
        return START_STICKY
    }

    private fun listen() {
        if (!running) return
        val i = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 3)
            putExtra(RecognizerIntent.EXTRA_CALLING_PACKAGE, packageName)
        }
        try { recognizer?.startListening(i) } catch (e: Exception) { restart(1500) }
    }

    private fun restart(delay: Long = 250) {
        main.removeCallbacksAndMessages(null)
        main.postDelayed({ listen() }, delay)
    }

    override fun onResults(results: Bundle?) {
        val heard = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION).orEmpty()
        var command: String? = null
        for (h in heard) {
            if (awaitingCommand && h.isNotBlank()) { command = h; break }
            val m = WAKE.find(h) ?: continue
            val rest = m.groupValues[3].trim()
            if (rest.isEmpty()) { awaitingCommand = true; Notifier.showHeadsUp(this, "Nia", "I'm listening…", 4203) } else command = rest
            break
        }
        if (command != null) {
            awaitingCommand = false
            deliver(command)
        }
        restart()
    }

    private fun deliver(command: String) {
        val i = Intent(this, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT)
            putExtra(EXTRA_COMMAND, command)
        }
        try {
            startActivity(i) // allowed in background because Nia holds "Display over other apps"
        } catch (e: Exception) {
            Notifier.showHeadsUp(this, "Nia heard you", command)
        }
    }

    override fun onError(error: Int) {
        restart(if (error == SpeechRecognizer.ERROR_RECOGNIZER_BUSY || error == SpeechRecognizer.ERROR_CLIENT) 1200 else 300)
    }

    override fun onDestroy() {
        running = false
        main.removeCallbacksAndMessages(null)
        recognizer?.destroy()
        recognizer = null
        super.onDestroy()
    }

    override fun onReadyForSpeech(params: Bundle?) {}
    override fun onBeginningOfSpeech() {}
    override fun onRmsChanged(rmsdB: Float) {}
    override fun onBufferReceived(buffer: ByteArray?) {}
    override fun onEndOfSpeech() {}
    override fun onPartialResults(partialResults: Bundle?) {}
    override fun onEvent(eventType: Int, params: Bundle?) {}
}
