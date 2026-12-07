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
}
