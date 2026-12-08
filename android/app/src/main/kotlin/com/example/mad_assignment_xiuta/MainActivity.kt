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
                            "cache_put" -> {
                                database.putCache(
                                    call.argument<String>("owner_id").orEmpty(),
                                    call.argument<String>("cache_key").orEmpty(),
                                    call.argument<String>("json_value").orEmpty()
                                )
                                result.success(null)
                            }
                            "cache_get" -> result.success(
                                database.getCache(
                                    call.argument<String>("owner_id").orEmpty(),
                                    call.argument<String>("cache_key").orEmpty()
                                )
                            )
                            "queue_report" -> {
                                database.queueReport(
                                    call.argument<String>("owner_id").orEmpty(),
                                    call.argument<String>("request_id").orEmpty(),
                                    call.argument<String>("location_id").orEmpty(),
                                    call.argument<String>("room_id").orEmpty(),
                                    call.argument<String>("category_id").orEmpty(),
                                    call.argument<String>("location_name").orEmpty(),
                                    call.argument<String>("room_name").orEmpty(),
                                    call.argument<String>("category_name").orEmpty(),
                                    call.argument<String>("description").orEmpty(),
                                    call.argument<String>("created_at").orEmpty()
                                )
                                result.success(null)
                            }
                            "queued_reports" -> result.success(
                                database.queuedReports(
                                    call.argument<String>("owner_id").orEmpty()
                                )
                            )
                            "remove_queued_report" -> {
                                database.removeQueuedReport(
                                    call.argument<String>("owner_id").orEmpty(),
                                    call.argument<String>("request_id").orEmpty()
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

private class DraftDatabase(context: Context) : SQLiteOpenHelper(context, "xiuta.db", null, 2) {
    private val fields = arrayOf("building", "room", "category", "description")

    override fun onCreate(db: SQLiteDatabase) {
        createDraftsTable(db)
        createOfflineTables(db)
    }

    private fun createDraftsTable(db: SQLiteDatabase) {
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

    private fun createOfflineTables(db: SQLiteDatabase) {
        db.execSQL(
            """
            CREATE TABLE local_cache (
                owner_id TEXT NOT NULL,
                cache_key TEXT NOT NULL,
                json_value TEXT NOT NULL,
                updated_at INTEGER NOT NULL,
                PRIMARY KEY (owner_id, cache_key)
            )
            """.trimIndent()
        )
        db.execSQL(
            """
            CREATE TABLE pending_reports (
                request_id TEXT PRIMARY KEY,
                owner_id TEXT NOT NULL,
                location_id TEXT NOT NULL,
                room_id TEXT NOT NULL,
                category_id TEXT NOT NULL,
                location_name TEXT NOT NULL,
                room_name TEXT NOT NULL,
                category_name TEXT NOT NULL,
                description TEXT NOT NULL,
                created_at TEXT NOT NULL
            )
            """.trimIndent()
        )
        db.execSQL("CREATE INDEX pending_reports_owner ON pending_reports(owner_id, created_at)")
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        if (oldVersion < 2) createOfflineTables(db)
        if (newVersion > 2) error("Missing XiuTa database migration from $oldVersion to $newVersion")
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

    fun putCache(owner: String, key: String, value: String) {
        val values = ContentValues().apply {
            put("owner_id", owner)
            put("cache_key", key)
            put("json_value", value)
            put("updated_at", System.currentTimeMillis())
        }
        writableDatabase.insertWithOnConflict(
            "local_cache", null, values, SQLiteDatabase.CONFLICT_REPLACE
        )
    }

    fun getCache(owner: String, key: String): String? = readableDatabase.query(
        "local_cache",
        arrayOf("json_value"),
        "owner_id = ? AND cache_key = ?",
        arrayOf(owner, key),
        null,
        null,
        null,
        "1"
    ).use { cursor -> if (cursor.moveToFirst()) cursor.getString(0) else null }

    fun queueReport(
        owner: String,
        requestId: String,
        locationId: String,
        roomId: String,
        categoryId: String,
        locationName: String,
        roomName: String,
        categoryName: String,
        description: String,
        createdAt: String
    ) {
        val values = ContentValues().apply {
            put("request_id", requestId)
            put("owner_id", owner)
            put("location_id", locationId)
            put("room_id", roomId)
            put("category_id", categoryId)
            put("location_name", locationName)
            put("room_name", roomName)
            put("category_name", categoryName)
            put("description", description)
            put("created_at", createdAt)
        }
        writableDatabase.insertWithOnConflict(
            "pending_reports", null, values, SQLiteDatabase.CONFLICT_REPLACE
        )
    }

    fun queuedReports(owner: String): List<Map<String, Any>> = readableDatabase.query(
        "pending_reports",
        arrayOf(
            "request_id", "location_id", "room_id", "category_id", "location_name",
            "room_name", "category_name", "description", "created_at"
        ),
        "owner_id = ?",
        arrayOf(owner),
        null,
        null,
        "created_at DESC"
    ).use { cursor ->
        buildList {
            while (cursor.moveToNext()) {
                add(buildMap {
                    put("request_id", cursor.getString(0))
                    put("location_id", cursor.getString(1))
                    put("room_id", cursor.getString(2))
                    put("category_id", cursor.getString(3))
                    put("location_name", cursor.getString(4))
                    put("room_name", cursor.getString(5))
                    put("category_name", cursor.getString(6))
                    put("description", cursor.getString(7))
                    put("created_at", cursor.getString(8))
                })
            }
        }
    }

    fun removeQueuedReport(owner: String, requestId: String) {
        writableDatabase.delete(
            "pending_reports", "request_id = ? AND owner_id = ?", arrayOf(requestId, owner)
        )
    }
}
