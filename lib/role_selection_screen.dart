import 'package:flutter/material.dart';
import '../constants.dart';
import '../widgets/custom_button.dart';
import '../widgets/wave_painter.dart';

class RoleSelectionScreen extends StatefulWidget {
  @override
  _RoleSelectionScreenState createState() => _RoleSelectionScreenState();
}

class _RoleSelectionScreenState extends State<RoleSelectionScreen> {
  bool _isChecked = false;

  void _navigateToPhoneAuth() {
    if (_isChecked) {
      Navigator.pushNamed(context, '/phone-auth');
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('Please agree to the Privacy Policy to continue.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      body: Column(
        children: [
          // Top Navigation Bar
          Container(
            height: 60,
            width: double.infinity,
            color: AppColors.primaryYellow,
            alignment: Alignment.center,
            child: Image.asset(
              'assets/taxigo_logo.png',
              height: 40,
              fit: BoxFit.contain,
            ),
          ),

          Expanded(
            child: SingleChildScrollView(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: AppSpacing.xl),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(height: AppSpacing.lg),
                    Text(
                      'Start your journey with us.',
                      style: AppTextStyles.subtitle,
                      textAlign: TextAlign.center,
                    ),
                    SizedBox(height: AppSpacing.xxxl),

                    // Sign Up Button
                    CustomButton(
                      text: 'Sign Up',
                      onPressed: _navigateToPhoneAuth,
                    ),
                    SizedBox(height: AppSpacing.lg),

                    // Sign In Button - Changed to ElevatedButton for secondary style
                    SizedBox(
                      width: double.infinity,
                      height: AppDimensions.buttonHeight,
                      child: ElevatedButton(
                        onPressed: _navigateToPhoneAuth,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.grey[200], // Secondary color
                          shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(AppBorderRadius.circular),
                          ),
                        ),
                        child: Text(
                          'Sign In',
                          style: AppTextStyles.buttonText.copyWith(
                            color: AppColors.textDark, // Dark text for light background
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: AppSpacing.xxl),

                    // Privacy Policy Checkbox
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Checkbox(
                          value: _isChecked,
                          onChanged: (bool? value) {
                            setState(() {
                              _isChecked = value ?? false;
                            });
                          },
                          activeColor: AppColors.primaryYellow,
                        ),
                        Expanded(
                          child: GestureDetector(
                            onTap: () {
                              // You can add navigation to a Privacy Policy screen here
                            },
                            child: RichText(
                              text: TextSpan(
                                text: 'I agree to the ',
                                style: AppTextStyles.subtitle
                                    .copyWith(color: Colors.grey[700]),
                                children: [
                                  TextSpan(
                                    text: 'Privacy Policy',
                                    style: AppTextStyles.subtitle.copyWith(
                                      color: AppColors.primaryYellow,
                                      fontWeight: FontWeight.bold,
                                      decoration: TextDecoration.underline,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Bottom waves
          Container(
            height: 250,
            child: CustomPaint(
              painter: WavePainter(),
              size: Size(double.infinity, 250),
            ),
          ),
        ],
      ),
    );
  }
}

