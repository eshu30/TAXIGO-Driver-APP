import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'otp_verification_screen.dart';
import '../constants.dart';
import '../widgets/wave_painter.dart';
import '../widgets/custom_button.dart';

class PhoneAuthScreen extends StatefulWidget {
  @override
  _PhoneAuthScreenState createState() => _PhoneAuthScreenState();
}

class _PhoneAuthScreenState extends State<PhoneAuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _phoneController = TextEditingController();
  bool _rememberMe = false;
  bool _isLoading = false;

  final supabase = Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _loadRememberedPhone();
  }

  Future<void> _loadRememberedPhone() async {
    final prefs = await SharedPreferences.getInstance();
    final savedPhone = prefs.getString('rememberedPhone');
    if (savedPhone != null && mounted) {
      setState(() {
        _phoneController.text = savedPhone;
        _rememberMe = true;
      });
    }
  }

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();

    if (_formKey.currentState!.validate()) {
      setState(() => _isLoading = true);
      final phone = '+91${_phoneController.text.trim()}';

      try {
        // Save phone to shared preferences if remember me is checked
        if (_rememberMe) {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('rememberedPhone', _phoneController.text.trim());
        }

        // Request OTP from Supabase
        await supabase.auth.signInWithOtp(phone: phone);

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('OTP sent to $phone')),
        );

        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => OTPVerificationScreen(phoneNumber: phone),
          ),
        );
      } catch (error) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: ${error.toString()}')),
        );
      } finally {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      body: Column(
        children: [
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
                child: Form(
                  key: _formKey,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(height: AppSpacing.lg),
                      Text(
                        'Enter your phone number to continue.',
                        style: AppTextStyles.subtitle,
                        textAlign: TextAlign.center,
                      ),
                      SizedBox(height: AppSpacing.xxl),
                      TextFormField(
                        controller: _phoneController,
                        keyboardType: TextInputType.phone,
                        maxLength: 10,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        decoration: InputDecoration(
                          labelText: 'Phone Number',
                          prefixText: '+91 ',
                          prefixStyle: TextStyle(
                              color: AppColors.textDark, fontSize: 16),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppBorderRadius.circular),
                          ),
                          counterText: '',
                        ),
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return 'Please enter your phone number';
                          }
                          if (value.length != 10) {
                            return 'Enter a valid 10-digit phone number';
                          }
                          return null;
                        },
                      ),
                      SizedBox(height: AppSpacing.lg),
                      Row(
                        children: [
                          Checkbox(
                            value: _rememberMe,
                            onChanged: (value) => setState(() => _rememberMe = value ?? false),
                            activeColor: AppColors.primaryYellow,
                          ),
                          Expanded(
                            child: Text(
                              'Remember this number',
                              style: AppTextStyles.subtitle.copyWith(color: Colors.grey[700]),
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: AppSpacing.lg),
                      SizedBox(height: AppSpacing.xxl),
                      CustomButton(
                        text: 'Continue',
                        onPressed: _isLoading ? null : _submit,
                        isLoading: _isLoading,
                      ),
                      SizedBox(height: AppSpacing.xxl),
                    ],
                  ),
                ),
              ),
            ),
          ),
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
