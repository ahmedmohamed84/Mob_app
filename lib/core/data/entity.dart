import 'package:flutter/material.dart';

enum FT { text, multiline, number, date, choice, ref }

class FieldDef {
  const FieldDef(
    this.key,
    this.label,
    this.type, {
    this.required = true,
    this.allowZero = false,
    this.options = const [],
    this.ref,
    this.refLabelKey = 'name',
    this.initial,
  });

  final String key, label;
  final FT type;
  final bool required;
  final bool allowZero;
  final List<(String, String)> options;
  final String? ref;
  final String refLabelKey;
  final Object? initial;
}

class EntityDef {
  const EntityDef({
    required this.collection,
    required this.title,
    required this.singular,
    required this.fields,
    required this.titleOf,
    required this.subtitleOf,
    this.trailingOf,
    this.defaults = const {},
    this.icon = Icons.folder_outlined,
    this.canDelete = false,
  });

  final String collection, title, singular;
  final List<FieldDef> fields;
  final String Function(Map<String, dynamic>) titleOf, subtitleOf;
  final String? Function(Map<String, dynamic>, String currency)? trailingOf;
  final Map<String, dynamic> defaults;
  final IconData icon;
  final bool canDelete;
}
