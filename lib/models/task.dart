import 'package:equatable/equatable.dart';

class Task extends Equatable {
  final int id;
  final String name;
  final int parentId;

  const Task({
    required this.id,
    required this.name,
    required this.parentId,
  });

  Task copyWith({int? id, String? name, int? parentId}) => Task(
        id: id ?? this.id,
        name: name ?? this.name,
        parentId: parentId ?? this.parentId,
      );

  factory Task.fromJson(Map<String, dynamic> json) => Task(
        id: json['indicator_to_mo_id'] as int,
        name: json['name'] as String,
        parentId: json['parent_id'] as int,
      );

  static int orderFromJson(Map<String, dynamic> json) =>
      json['order'] as int? ?? 0;

  Map<String, dynamic> toJson({required int order}) => {
        'indicator_to_mo_id': id,
        'name': name,
        'parent_id': parentId,
        'order': order,
      };

  @override
  List<Object?> get props => [id, name, parentId];
}