import 'package:flutter/material.dart';
import 'package:kanban_board/constants.dart';

Widget emptyColumn() {
  return Container(
    margin: const EdgeInsets.all(12),
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: AppColors.grey),
    ),
    child: const Center(
      child: Text(
        'No tasks',
        style: TextStyle(color: AppColors.white, fontSize: 12),
      ),
    ),
  );
}