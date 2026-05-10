import 'package:flutter/material.dart';
import '../constants.dart';
import '../widgets/custom_button.dart';
import '../widgets/wave_painter.dart';

class GetStartedScreen extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      body: Column(
        children: [
          // Modified Top Header (simple container with logo, reduced height, no rounded corners)
          Container(
            height: 60, // Reduced height
            width: double.infinity,
            color: AppColors.primaryYellow,
            alignment: Alignment.center,
            child: Image.asset(
              'assets/taxigo_logo.png',
              height: 40, // Adjust logo size as needed
              fit: BoxFit.contain,
            ),
          ),

          Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: AppSpacing.xl),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Welcome to Taxigo',
                    style: AppTextStyles.heading1,
                  ),
                  SizedBox(height: AppSpacing.lg),
                  Text(
                    'Your reliable ride partner',
                    style: AppTextStyles.bodyLarge.copyWith(
                      color: Colors.grey[600],
                    ),
                  ),
                  SizedBox(height: AppSpacing.xxxl + AppSpacing.lg),

                  // Get Started Button
                  CustomButton(
                    text: 'Get Started',
                    onPressed: () {
                      // Navigate to the new role selection screen
                      Navigator.pushNamed(context, '/role-selection');
                    },
                  ),
                ],
              ),
            ),
          ),

          // Bottom waves (kept height large)
          Container(
            height: 300, // Keep as is or increase if you want even bigger
            child: CustomPaint(
              painter: WavePainter(),
              size: Size(double.infinity, 300),
            ),
          ),
        ],
      ),
    );
  }
}

