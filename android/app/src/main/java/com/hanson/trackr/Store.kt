package com.hanson.trackr

import android.content.Context
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.util.AtomicFile
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.serialization.json.Json
import java.io.File
import java.time.LocalDate
import java.time.LocalDateTime
import java.util.concurrent.Executors

val json = Json { ignoreUnknownKeys = true; encodeDefaults = true; explicitNulls = false; coerceInputValues = true }

/** The one copy of everything, kept in a file on the phone. */
object Store {
    var data by mutableStateOf(AppData())
        private set
    var now: LocalDateTime by mutableStateOf(LocalDateTime.now())
    /** The Plan your day screen, opened by the morning reminder or from Today. */
    var planning by mutableStateOf(false)
    /** The day open on Nutrition, or null for today. */
    var foodDay by mutableStateOf<String?>(null)
    /** The page open on You, and a tab to jump to. */
    var youPage by mutableStateOf<YouPage?>(null)
    var goTo by mutableStateOf<Tab?>(null)
    /** The workout in progress, open over everything. */
    var training by mutableStateOf(false)

    private lateinit var app: Context
    private var loaded = false
    /** Sample data for the tests is never saved. */
    private var demo = false
    private val writer = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private val remind = Runnable { Reminders.refresh(app) }

    val date: LocalDate get() = now.toLocalDate()
    val today: String get() = Day.key(date)
    val minutes: Int get() = now.hour * 60 + now.minute

    private fun file() = File(app.filesDir, "trackr.json")

    @Synchronized fun start(context: Context) {
        if (loaded) return
        app = context.applicationContext
        loaded = true
        val file = AtomicFile(file())
        val raw = runCatching { file.readFully().decodeToString() }.getOrNull() ?: return
        runCatching { json.decodeFromString<AppData>(raw) }.onSuccess { old -> data = old.upToDate(today).let { if ("\"timedRemind\"" in raw) it else it.remindTimed(today) } }.onFailure {
            // Never overwrite data this version can't read. Keep a copy instead.
            File(app.filesDir, "trackr-backup-${System.currentTimeMillis()}.json").writeText(raw)
        }
    }

    fun change(edit: AppData.() -> AppData) {
        val new = data.edit()
        if (new == data) return
        data = new
        if (!demo) writer.execute {
            val file = AtomicFile(file())
            val out = file.startWrite()
            runCatching { out.write(json.encodeToString(new).encodeToByteArray()) }
                .onSuccess { file.finishWrite(out) }.onFailure { file.failWrite(out) }
        }
        // Waits a moment so typing doesn't reschedule on every letter.
        main.removeCallbacks(remind)
        main.postDelayed(remind, 800)
    }

    fun settings(edit: AppSettings.() -> AppSettings) = change { copy(settings = settings.edit()) }

    fun show(sample: AppData) {
        demo = true
        data = sample
    }

    fun backup(context: Context): File {
        val folder = File(context.cacheDir, "shared").apply { mkdirs() }
        return File(folder, "Trackr backup $today.json").apply { writeText(json.encodeToString(data)) }
    }

    /** Reads a backup file, or gives null if it isn't one. */
    fun read(context: Context, uri: Uri): AppData? = runCatching {
        val text = context.contentResolver.openInputStream(uri)!!.use { it.readBytes().decodeToString() }
        require("\"settings\"" in text && "\"items\"" in text)
        json.decodeFromString<AppData>(text).upToDate(today).run { copy(settings = settings.copy(welcomed = true)) }
    }.getOrNull()
}
