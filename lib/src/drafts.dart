import 'dart:convert';

import 'package:flutter/services.dart';

class Draft {
  const Draft({
    this.id,
    required this.building,
    required this.room,
    required this.category,
    required this.description,
  });

  final int? id;
  final String building;
  final String room;
  final String category;
  final String description;

  factory Draft.fromMap(Map<Object?, Object?> row) => Draft(
    id: row['id'] as int,
    building: row['building'] as String,
    room: row['room'] as String,
    category: row['category'] as String,
    description: row['description'] as String,
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'building': building,
    'room': room,
    'category': category,
    'description': description,
  };
}

class DraftStore {
  static const channel = MethodChannel('xiuta/drafts');

  const DraftStore({this.ownerId = 'local-demo-student'});

  final String ownerId;

  Future<List<Draft>> list() async {
    final rows = await channel.invokeListMethod<Map>('list', {
      'owner_id': ownerId,
    });
    return (rows ?? []).map(Draft.fromMap).toList();
  }

  Future<void> save(Draft draft) =>
      channel.invokeMethod('save', {...draft.toMap(), 'owner_id': ownerId});

  Future<void> delete(int id) =>
      channel.invokeMethod('delete', {'id': id, 'owner_id': ownerId});

  Future<void> cacheJson(String key, Object value) => channel.invokeMethod(
    'cache_put',
    {'owner_id': ownerId, 'cache_key': key, 'json_value': jsonEncode(value)},
  );

  Future<Object?> readCachedJson(String key) async {
    final value = await channel.invokeMethod<String>('cache_get', {
      'owner_id': ownerId,
      'cache_key': key,
    });
    return value == null ? null : jsonDecode(value) as Object?;
  }

  Future<void> queueReport(OfflineReport report) => channel.invokeMethod(
    'queue_report',
    {'owner_id': ownerId, ...report.toMap()},
  );

  Future<List<OfflineReport>> queuedReports() async {
    final rows = await channel.invokeListMethod<Map>('queued_reports', {
      'owner_id': ownerId,
    });
    return (rows ?? []).map(OfflineReport.fromMap).toList();
  }

  Future<void> removeQueuedReport(String requestId) => channel.invokeMethod(
    'remove_queued_report',
    {'owner_id': ownerId, 'request_id': requestId},
  );
}

class OfflineReport {
  const OfflineReport({
    required this.requestId,
    required this.locationId,
    required this.roomId,
    required this.categoryId,
    required this.locationName,
    required this.roomName,
    required this.categoryName,
    required this.description,
    required this.createdAt,
  });

  final String requestId;
  final String locationId;
  final String roomId;
  final String categoryId;
  final String locationName;
  final String roomName;
  final String categoryName;
  final String description;
  final String createdAt;

  factory OfflineReport.fromMap(Map<Object?, Object?> row) => OfflineReport(
    requestId: row['request_id'] as String,
    locationId: row['location_id'] as String,
    roomId: row['room_id'] as String,
    categoryId: row['category_id'] as String,
    locationName: row['location_name'] as String,
    roomName: row['room_name'] as String,
    categoryName: row['category_name'] as String,
    description: row['description'] as String,
    createdAt: row['created_at'] as String,
  );

  Map<String, Object?> toMap() => {
    'request_id': requestId,
    'location_id': locationId,
    'room_id': roomId,
    'category_id': categoryId,
    'location_name': locationName,
    'room_name': roomName,
    'category_name': categoryName,
    'description': description,
    'created_at': createdAt,
  };

  Map<String, dynamic> toReportMap() => {
    'id': requestId,
    'client_request_id': requestId,
    'report_code': 'Waiting to sync',
    'description': description,
    'status': 'pending',
    'created_at': createdAt,
    'is_offline_pending': true,
    'facility_locations': {'name': locationName},
    'facility_rooms': {'name': roomName},
    'facility_categories': {'name': categoryName},
  };
}
