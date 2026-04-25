import 'package:flutter/material.dart';
import 'package:kanban_board/constants.dart';


Widget columnHeader({required int folderId, required int taskCount, required Color color}) {
  return Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
    child: Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Папка $folderId',
                style: const TextStyle(
                  color: AppColors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.3,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.grey,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '$taskCount',
                style: const TextStyle(
                  color: AppColors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Divider(color: color.withAlpha(100), thickness: 5, radius: BorderRadius.circular(5),),
      ],
    ),
  );
}