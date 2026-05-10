// lib/widgets/seat_counter_card.dart
import 'package:flutter/material.dart';
import '../constants.dart';

class SeatCounterCard extends StatelessWidget {
  final int availableSeats;
  final int totalSeats;
  final ValueChanged<int> onSeatsChanged;

  const SeatCounterCard({
    Key? key,
    required this.availableSeats,
    this.totalSeats = 4,
    required this.onSeatsChanged,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final currentSeats = totalSeats - availableSeats;

    Color getAvailableSeatsColor() {
      if (availableSeats >= 3) return AppColors.successGreen;
      if (availableSeats == 2) return AppColors.warningOrange;
      return AppColors.errorRed;
    }

    return Container(
      margin: EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      padding: EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(AppBorderRadius.md),
        boxShadow: [
          BoxShadow(
            color: AppColors.cardShadow,
            spreadRadius: 1,
            blurRadius: 10,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Manage Your Seats',
            style: AppTextStyles.bodyLarge.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: AppSpacing.md),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Available Seats',
                    style: AppTextStyles.bodySmall,
                  ),
                  SizedBox(height: AppSpacing.xs),
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.sm,
                    ),
                    decoration: BoxDecoration(
                      color: getAvailableSeatsColor().withOpacity(0.1),
                      border: Border.all(color: getAvailableSeatsColor(), width: 2),
                      borderRadius: BorderRadius.circular(AppBorderRadius.sm),
                    ),
                    child: Text(
                      '$availableSeats',
                      style: AppTextStyles.bodyLarge.copyWith(
                        fontWeight: FontWeight.bold,
                        color: getAvailableSeatsColor(),
                      ),
                    ),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text(
                    'Occupied Seats',
                    style: AppTextStyles.bodySmall,
                  ),
                  SizedBox(height: AppSpacing.xs),
                  Row(
                    children: [
                      IconButton(
                        onPressed: currentSeats > 0 ? () {
                          onSeatsChanged(availableSeats + 1);
                        } : null,
                        icon: Icon(Icons.remove_circle_outline),
                        color: AppColors.errorRed,
                      ),
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg,
                          vertical: AppSpacing.sm,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primaryYellow,
                          borderRadius: BorderRadius.circular(AppSpacing.lg),
                        ),
                        child: Text(
                          '$currentSeats/$totalSeats',
                          style: AppTextStyles.bodyLarge.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: availableSeats > 0 ? () {
                          onSeatsChanged(availableSeats - 1);
                        } : null,
                        icon: Icon(Icons.add_circle_outline),
                        color: AppColors.successGreen,
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}