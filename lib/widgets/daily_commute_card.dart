import 'package:flutter/material.dart';
import '../constants.dart';
import '../models/daily_route.dart';

class DailyCommuteCard extends StatefulWidget {
  final DailyRoute dailyRoute;
  final VoidCallback onEdit;

  const DailyCommuteCard({
    Key? key,
    required this.dailyRoute,
    required this.onEdit,
  }) : super(key: key);

  @override
  State<DailyCommuteCard> createState() => _DailyCommuteCardState();
}

class _DailyCommuteCardState extends State<DailyCommuteCard> {
  bool _showAllReviews = false;

  // Dummy reviews (used only if none exist in dailyRoute)
  final List<String> _dummyReviews = [
    "Great ride, very comfortable!",
    "Driver was polite and punctual.",
    "Would definitely ride again.",
    "Smooth journey, no delays.",
  ];

  String _formatDays(List<String> days) {
    if (days.isEmpty) return 'No days selected';
    if (days.length == 7) return 'Daily';
    if (days.length == 5 &&
        days.contains('Monday') &&
        days.contains('Tuesday') &&
        days.contains('Wednesday') &&
        days.contains('Thursday') &&
        days.contains('Friday')) {
      return 'Weekdays';
    }
    if (days.length == 2 &&
        days.contains('Saturday') &&
        days.contains('Sunday')) {
      return 'Weekends';
    }
    return days.map((day) => day.substring(0, 3)).join(', ');
  }

  @override
  Widget build(BuildContext context) {
    // Use real reviews if available, otherwise dummy ones
    final reviews =
        widget.dailyRoute.reviews.isNotEmpty ? widget.dailyRoute.reviews : _dummyReviews;

    final reviewsToShow = _showAllReviews ? reviews : reviews.take(2).toList();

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
        border: Border.all(
          color: AppColors.primaryYellow.withOpacity(0.3),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          /// Header
          Row(
            children: [
              Container(
                padding: EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: AppColors.primaryYellow.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(AppSpacing.sm),
                ),
                child: Icon(
                  Icons.commute,
                  color: AppColors.primaryYellow,
                  size: 20,
                ),
              ),
              SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Daily Commute',
                      style: AppTextStyles.bodyLarge.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      widget.dailyRoute.destinationName ?? 'No destination set',
                      style: AppTextStyles.bodySmall,
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: widget.onEdit,
                icon: Icon(
                  Icons.edit,
                  color: Colors.grey[600],
                  size: 20,
                ),
                tooltip: 'Edit commute details',
              ),
            ],
          ),

          SizedBox(height: AppSpacing.md),

          /// Pickup Points
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Preferred Pickup Points',
                style: AppTextStyles.bodySmall.copyWith(
                  fontWeight: FontWeight.w500,
                ),
              ),
              SizedBox(height: AppSpacing.xs),
              if (widget.dailyRoute.preferredPickupNames.isNotEmpty)
                ...widget.dailyRoute.preferredPickupNames.map((point) => Padding(
                      padding: EdgeInsets.only(left: AppSpacing.lg),
                      child: Text(
                        "• $point",
                        style: AppTextStyles.bodySmall,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ))
              else
                Padding(
                  padding: EdgeInsets.only(left: AppSpacing.lg),
                  child: Text(
                    "• No pickup points set",
                    style: AppTextStyles.bodySmall.copyWith(
                      color: Colors.grey[600],
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),
            ],
          ),

          SizedBox(height: AppSpacing.md),

          /// Commute Time & Days
          Container(
            padding: EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: Colors.grey[50],
              borderRadius: BorderRadius.circular(AppSpacing.sm),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Icon(
                        Icons.access_time,
                        size: 16,
                        color: Colors.grey[600],
                      ),
                      SizedBox(width: AppSpacing.sm),
                      Flexible(
                        child: Text(
                          widget.dailyRoute.commuteTime.isNotEmpty
                              ? widget.dailyRoute.commuteTime
                              : 'No time set',
                          style: AppTextStyles.bodySmall.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 1,
                  height: 20,
                  color: Colors.grey[300],
                ),
                SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Row(
                    children: [
                      Icon(
                        Icons.calendar_today,
                        size: 16,
                        color: Colors.grey[600],
                      ),
                      SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          _formatDays(widget.dailyRoute.operatingDays),
                          style: AppTextStyles.bodySmall.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          SizedBox(height: AppSpacing.md),

          /// Reviews Section
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Passenger Reviews',
                style: AppTextStyles.bodySmall.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              SizedBox(height: AppSpacing.xs),
              ...reviewsToShow.map((review) => Padding(
                    padding: EdgeInsets.only(left: AppSpacing.lg, bottom: AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        /// Dummy stars (always 4/5 for now)
                        Row(
                          children: List.generate(5, (index) {
                            return Icon(
                              index < 4 ? Icons.star : Icons.star_border,
                              size: 16,
                              color: Colors.amber,
                            );
                          }),
                        ),
                        SizedBox(height: AppSpacing.xs),

                        /// Review text
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.comment, size: 14, color: Colors.grey[600]),
                            SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Text(
                                review,
                                style: AppTextStyles.bodySmall,
                                softWrap: true,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  )),

              /// Expand/Collapse Button
              if (reviews.length > 2)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () {
                      setState(() {
                        _showAllReviews = !_showAllReviews;
                      });
                    },
                    child: Text(
                      _showAllReviews ? "Show Less" : "See All Reviews",
                      style: TextStyle(color: AppColors.primaryYellow),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
