package com.example.mad_assignment_xiuta

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val database by lazy { DraftDatabase(applicationContext) }
    private val executor = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "xiuta/drafts")
            .setMethodCallHandler { call, result ->
                executor.execute {
                    try {
                        when (call.method) {
                            "list" -> result.success(
                                database.list(call.argument<String>("owner_id").orEmpty())
                            )
                            "save" -> {
                                database.save(
                                    call.argument<String>("owner_id").orEmpty(),
                                    call.argument<Number>("id")?.toLong(),
                                    call.argument<String>("building").orEmpty(),
                                    call.argument<String>("room").orEmpty(),
                                    call.argument<String>("category").orEmpty(),
                                    call.argument<String>("description").orEmpty()
                                )
                                result.success(null)
                            }
                            "delete" -> {
                                database.delete(
                                    call.argument<String>("owner_id").orEmpty(),
                                    requireNotNull(call.argument<Number>("id")).toLong()
                                )
                                result.success(null)
                            }
                            else -> result.notImplemented()
                        }
                    } catch (_: Exception) {
                        result.error("draft_storage", "Could not access local drafts.", null)
                    }
                }
            }
    }

    override fun onDestroy() {
        executor.execute { database.close() }
        executor.shutdown()
        super.onDestroy()
    }
}

private class DraftDatabase(context: Context) : SQLiteOpenHelper(context, "xiuta.db", null, 1) {
    private val fields = arrayOf("building", "room", "category", "description")

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL(
            """
            CREATE TABLE report_drafts (
                id INTEGER PRIMARY KEY,
                owner_id TEXT NOT NULL,
                building TEXT NOT NULL,
                room TEXT NOT NULL,
                category TEXT NOT NULL,
                description TEXT NOT NULL,
                updated_at INTEGER NOT NULL
            )
            """.trimIndent()
        )
        db.execSQL("CREATE INDEX report_drafts_owner ON report_drafts(owner_id, updated_at)")
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        error("Missing XiuTa database migration from $oldVersion to $newVersion")
    }

    fun list(owner: String): List<Map<String, Any>> = readableDatabase.query(
        "report_drafts",
        arrayOf("id", *fields),
        "owner_id = ?",
        arrayOf(owner),
        null,
        null,
        "updated_at DESC, id DESC"
    ).use { cursor ->
        buildList {
            while (cursor.moveToNext()) {
                add(buildMap {
                    put("id", cursor.getLong(0))
                    fields.forEachIndexed { index, field -> put(field, cursor.getString(index + 1)) }
                })
            }
        }
    }

    fun save(owner: String, id: Long?, building: String, room: String, category: String, description: String) {
        val values = ContentValues().apply {
            put("owner_id", owner)
            put("building", building)
            put("room", room)
            put("category", category)
            put("description", description)
            put("updated_at", System.currentTimeMillis())
        }
        if (id == null) {
            writableDatabase.insertOrThrow("report_drafts", null, values)
        } else {
            check(writableDatabase.update("report_drafts", values, "id = ? AND owner_id = ?",
                arrayOf(id.toString(), owner)) == 1)
        }
    }

    fun delete(owner: String, id: Long) {
        writableDatabase.delete("report_drafts", "id = ? AND owner_id = ?", arrayOf(id.toString(), owner))
    }
}
