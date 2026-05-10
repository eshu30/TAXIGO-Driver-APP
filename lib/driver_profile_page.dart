// lib/screens/profile_setup_screen.dart
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'dart:async';
import '../constants.dart';
import '../widgets/custom_button.dart';
import '../widgets/custom_input_field.dart';

class DriverProfilePage extends StatelessWidget {
  const DriverProfilePage({super.key});

  @override
  Widget build(BuildContext context) => ProfileSetupScreen();
}

class ProfileSetupScreen extends StatefulWidget {
  // FIX 1: Removed the non-ASCII/regex string [^\x00-\x7F\s]
  @override
  _ProfileSetupScreenState createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _vehicleController = TextEditingController();
  final TextEditingController _typeController = TextEditingController();
  final TextEditingController _seatController = TextEditingController();
  
  // Daily commute controllers
  final TextEditingController _routeNameController = TextEditingController();
  final TextEditingController _startLocationController = TextEditingController();
  final TextEditingController _endLocationController = TextEditingController();
  final TextEditingController _startTimeController = TextEditingController();
  final TextEditingController _endTimeController = TextEditingController();
  
  Position? _selectedStartLocation;
  Position? _selectedEndLocation;
  Position? _currentLocation;
  List<String> _selectedDays = [];
  bool _isLoading = false;
  bool _gettingLocation = false;
  
  TimeOfDay? _selectedStartTime;
  TimeOfDay? _selectedEndTime;
  
  final List<String> _weekDays = [
    'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'
  ];

  @override
  void initState() {
    super.initState();
    _getCurrentLocation();
    _loadExistingProfile(); 
  }

  // --------------------------------------------------------
  // Method to fetch and populate existing data
  // --------------------------------------------------------
  Future<void> _loadExistingProfile() async {
    final supabase = Supabase.instance.client;
    final userId = supabase.auth.currentUser?.id;

    if (userId == null || !mounted) return;

    setState(() {
      _isLoading = true;
    });

    try {
      // 1. Fetch Driver Profile
      final driverProfile = await supabase
          .from('drivers')
          .select('*')
          .eq('id', userId)
          // FIX 2: Supabase method chain is correct
          .single() 
          .maybeSingle();

      if (driverProfile != null && mounted) {
        _nameController.text = driverProfile['full_name'] ?? '';
        _phoneController.text = driverProfile['phone_number'] ?? '';
        _vehicleController.text = driverProfile['vehicle_number'] ?? '';
        _typeController.text = driverProfile['vehicle_type'] ?? '';
        _seatController.text = (driverProfile['seat_capacity'] ?? 4).toString();
      }

      // 2. Fetch Daily Route (Assuming one main route per driver)
      final dailyRoute = await supabase
          .from('daily_routes')
          .select('*')
          .eq('driver_id', userId)
          .order('created_at', ascending: false) // Get the latest route
          .limit(1)
          // FIX 3: Supabase method chain is correct
          .single() 
          .maybeSingle();

      if (dailyRoute != null && mounted) {
        _routeNameController.text = dailyRoute['route_name'] ?? '';
        _startLocationController.text = dailyRoute['start_location_address'] ?? '';
        _endLocationController.text = dailyRoute['end_location_address'] ?? '';
        
        // Handle operating days
        _selectedDays = List<String>.from(dailyRoute['operating_days'] ?? []);

        // Handle time parsing from 'HH:MM:SS' string
        if (dailyRoute['start_time'] is String) {
          final parts = (dailyRoute['start_time'] as String).split(':');
          if (parts.length >= 2) {
            final hour = int.tryParse(parts[0]) ?? 0;
            final minute = int.tryParse(parts[1]) ?? 0;
            _selectedStartTime = TimeOfDay(hour: hour, minute: minute);
            _startTimeController.text = _selectedStartTime!.format(context);
          }
        }
        if (dailyRoute['end_time'] is String) {
          final parts = (dailyRoute['end_time'] as String).split(':');
          if (parts.length >= 2) {
            final hour = int.tryParse(parts[0]) ?? 0;
            final minute = int.tryParse(parts[1]) ?? 0;
            _selectedEndTime = TimeOfDay(hour: hour, minute: minute);
            _endTimeController.text = _selectedEndTime!.format(context);
          }
        }
        
        // Populate position objects (simplified for brevity, main data is address)
        _selectedStartLocation = (dailyRoute['start_location_lat'] != null)
            ? Position(
                latitude: dailyRoute['start_location_lat'],
                longitude: dailyRoute['start_location_lng'],
                timestamp: DateTime.now(), 
                accuracy: 0.0, // Use doubles for accuracy/altitude
                altitude: 0.0, 
                heading: 0.0, 
                speed: 0.0, 
                speedAccuracy: 0.0,
                altitudeAccuracy: 0.0, 
                //  FIX 4: Added required 'headingAccuracy' parameter
                headingAccuracy: 0.0,
              )
            : null;
        _selectedEndLocation = (dailyRoute['end_location_lat'] != null)
            ? Position(
                latitude: dailyRoute['end_location_lat'],
                longitude: dailyRoute['end_location_lng'],
                timestamp: DateTime.now(), 
                accuracy: 0.0, 
                altitude: 0.0, 
                heading: 0.0, 
                speed: 0.0, 
                speedAccuracy: 0.0,
                altitudeAccuracy: 0.0, 
                //  FIX 5: Added required 'headingAccuracy' parameter
                headingAccuracy: 0.0,
              )
            : null;

        // Force rebuild to show pre-loaded days
        setState(() {}); 
      }
    } on PostgrestException catch (e) {
      print("Postgrest Error loading existing profile: ${e.message}");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Database error: ${e.message}')),
        );
      }
    } catch (e) {
      print("Error loading existing profile: $e");
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  // --- [ Other methods remain unchanged ] ---

  Future<void> _getCurrentLocation() async {
  try {
    setState(() {
    _gettingLocation = true;
    });
    
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Location services are disabled.')),
        );
      }
      setState(() {
        _gettingLocation = false;
      });
      return;
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.whileInUse || 
      permission == LocationPermission.always) {
      Position position = await Geolocator.getCurrentPosition();
      setState(() {
        _currentLocation = position;
      });
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Location permission denied.')),
        );
      }
    }
  } catch (e) {
    print('Error getting location: $e');
  } finally {
    if (mounted) {
      setState(() {
      _gettingLocation = false;
      });
    }
  }
  }

  Future<void> _selectTime(TextEditingController controller, bool isStartTime) async {
  final TimeOfDay? picked = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.now(),
    initialEntryMode: TimePickerEntryMode.input,
  );
  if (picked != null) {
    if (isStartTime) {
      setState(() {
        _selectedStartTime = picked;
      });
    } else {
      setState(() {
        _selectedEndTime = picked;
      });
    }
    controller.text = picked.format(context);
  }
  }

  Future<void> _useCurrentLocationFor(bool isStartLocation) async {
  if (_currentLocation == null) {
    if (!_gettingLocation) {
      await _getCurrentLocation();
    }
    if (_currentLocation == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to get current location')),
        );
      }
      return;
    }
  }

  try {
    List<Placemark> placemarks = await placemarkFromCoordinates(
      _currentLocation!.latitude,
      _currentLocation!.longitude,
    );
    
    if (placemarks.isNotEmpty) {
      final placemark = placemarks.first;
      // Use name/street/locality for a better address string
      final address = '${placemark.name ?? ''}, ${placemark.street ?? ''}, ${placemark.locality ?? ''}';
      
      if (isStartLocation) {
        _startLocationController.text = address.trim().replaceAll(RegExp(r',\s*,'), ', ').replaceAll(RegExp(r'^\s*,*|,*$'), '');
        _selectedStartLocation = _currentLocation;
      } else {
        _endLocationController.text = address.trim().replaceAll(RegExp(r',\s*,'), ', ').replaceAll(RegExp(r'^\s*,*|,*$'), '');
        _selectedEndLocation = _currentLocation;
      }
    }
  } catch (e) {
    print('Error getting address: $e');
    // Fallback to coordinates
    if (isStartLocation) {
      _startLocationController.text = '${_currentLocation!.latitude}, ${_currentLocation!.longitude}';
      _selectedStartLocation = _currentLocation;
    } else {
      _endLocationController.text = '${_currentLocation!.latitude}, ${_currentLocation!.longitude}';
      _selectedEndLocation = _currentLocation;
    }
  }
  }

  Future<void> _saveProfile() async {
  // 1. Validation (Same as before - no change needed)
  if (_nameController.text.isEmpty ||
    _phoneController.text.isEmpty ||
    _vehicleController.text.isEmpty) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please fill all personal details')),
      );
    }
    return;
  }

  if (_routeNameController.text.isEmpty ||
    _startLocationController.text.isEmpty ||
    _endLocationController.text.isEmpty ||
    _selectedDays.isEmpty ||
    _selectedStartTime == null ||
    _selectedEndTime == null) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please complete your daily commute information')),
      );
    }
    return;
  }

  setState(() {
    _isLoading = true;
  });

  try {
    final supabase = Supabase.instance.client;
    final userId = supabase.auth.currentUser?.id;

    if (userId == null) {
    throw Exception("User is not logged in.");
    }

    // 2. Prepare Driver Profile Data (No change needed)
    final driverProfile = {
    'id': userId,
    'full_name': _nameController.text,
    'phone_number': _phoneController.text,
    'vehicle_number': _vehicleController.text,
    'vehicle_type': _typeController.text,
    'seat_capacity': int.tryParse(_seatController.text) ?? 4,
    'onboarding_status': 'complete', // Set status on success
    };

    // 3. Prepare Daily Route Data (No change needed)
    final startTimeDB = '${_selectedStartTime!.hour.toString().padLeft(2, '0')}:${_selectedStartTime!.minute.toString().padLeft(2, '0')}:00';
    final endTimeDB = '${_selectedEndTime!.hour.toString().padLeft(2, '0')}:${_selectedEndTime!.minute.toString().padLeft(2, '0')}:00';

    final dailyRouteMap = {
    'driver_id': userId, // CRUCIAL: Used for identifying the row
    'route_name': _routeNameController.text,
    'start_location_address': _startLocationController.text,
    'end_location_address': _endLocationController.text,
    'start_location_lat': _selectedStartLocation?.latitude,
    'start_location_lng': _selectedStartLocation?.longitude,
    'end_location_lat': _selectedEndLocation?.latitude,
    'end_location_lng': _selectedEndLocation?.longitude,
    'start_time': startTimeDB,
    'end_time': endTimeDB,
    'operating_days': _selectedDays,
    };

    // 4. Save to Supabase
    // Driver Profile: UPSERT is correct for creating/updating
    await supabase.from('drivers').upsert(driverProfile, onConflict: 'id');
    
    // Daily Route: UPSERT (assuming unique constraint on driver_id)
    await supabase.from('daily_routes').upsert(dailyRouteMap, onConflict: 'driver_id');

    // 5. Success! Navigate to the home screen.
    if (mounted) {
      Navigator.pushReplacementNamed(context, '/driver-home');
    }

  } on PostgrestException catch (error) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error saving profile: ${error.message}')),
      );
    }
  } catch (error) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('An unexpected error occurred: $error')),
      );
    }
  } finally {
    if (mounted) {
      setState(() {
        _isLoading = false;
      });
    }
  }
  }

  @override
  Widget build(BuildContext context) {
    // ... rest of your build method (no changes needed)
    return Scaffold(
    // backgroundColor: AppColors.white, // Assuming this is in constants.dart
    appBar: AppBar(
    backgroundColor: AppColors.primaryYellow,
    elevation: 0,
    centerTitle: true,
    title: Container(
      width: 120,
      height: 40,
      child: Image.asset(
      'assets/taxigo_logo.png', // Make sure this path is correct
      fit: BoxFit.contain,
      ),
    ),
    ),
    body: SingleChildScrollView(
    // padding: EdgeInsets.all(AppSpacing.xl),
    padding: const EdgeInsets.all(24), // Using a fallback
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
      Text(
        'Complete Your Profile',
        // style: AppTextStyles.heading3,
        style: Theme.of(context).textTheme.headlineMedium, // Fallback
      ),
      // SizedBox(height: AppSpacing.xl),
      const SizedBox(height: 24),

      // Profile Photo
      Center(
        child: Stack(
          children: [
            CircleAvatar(
            // radius: AppDimensions.profileImageRadius,
            radius: 50, // Fallback
            backgroundColor: Colors.grey[200],
            child: Icon(
              Icons.person,
              size: 60,
              color: Colors.grey[400],
            ),
            ),
            Positioned(
            bottom: 0,
            right: 0,
            child: Container(
              decoration: BoxDecoration(
              // color: AppColors.primaryYellow,
              color: Colors.yellow, // Fallback
              shape: BoxShape.circle,
              ),
              child: IconButton(
              // icon: Icon(Icons.camera_alt, color: AppColors.textDark),
              icon: const Icon(Icons.camera_alt, color: Colors.black), // Fallback
              onPressed: () {
                // Image picker logic
              },
              ),
            ),
            ),
          ],
        ),
      ),
      
      // SizedBox(height: AppSpacing.xxl),
      const SizedBox(height: 32),
      
      // Personal Information Section
      Text(
        'Personal Information',
        // style: AppTextStyles.heading3.copyWith(fontSize: 20),
        style: Theme.of(context).textTheme.headlineSmall, // Fallback
      ),
      // SizedBox(height: AppSpacing.lg),
      const SizedBox(height: 16),
      
      CustomInputField(
        label: 'Full Name',
        controller: _nameController,
        icon: Icons.person,
      ),
      // SizedBox(height: AppSpacing.lg),
      const SizedBox(height: 16),
      
      CustomInputField(
        label: 'Phone Number',
        controller: _phoneController,
        icon: Icons.phone,
      ),
      // SizedBox(height: AppSpacing.lg),
      const SizedBox(height: 16),
      
      
      CustomInputField(
        label: 'Vehicle Number',
        controller: _vehicleController,
        icon: Icons.directions_car,
      ),
      // SizedBox(height: AppSpacing.lg),
      const SizedBox(height: 16),

      CustomInputField(
        label: 'Vehicle Type',
        controller: _typeController,
        icon: Icons.directions_car,
      ),
      // SizedBox(height: AppSpacing.lg),
      const SizedBox(height: 16),

      CustomInputField(
        label: 'Number of Seats',
        controller: _seatController,
        icon: Icons.directions_car,
        keyboardType: TextInputType.number, // Good to add
      ),
      
      // SizedBox(height: AppSpacing.xxl),
      const SizedBox(height: 32),
      
      // Daily Commute Section
      Row(
        children: [
        // Icon(Icons.commute, color: AppColors.primaryYellow),
        Icon(Icons.commute, color: Colors.yellow.shade700), // Fallback
        // SizedBox(width: AppSpacing.sm),
        const SizedBox(width: 8),
        Text(
          'Daily Commute Information',
          // style: AppTextStyles.heading3.copyWith(fontSize: 20),
          style: Theme.of(context).textTheme.headlineSmall, // Fallback
        ),
        ],
      ),
      // SizedBox(height: AppSpacing.sm),
      const SizedBox(height: 8),
      Text(
        'This helps us match you with passengers on your regular route',
        // style: AppTextStyles.bodySmall,
        style: Theme.of(context).textTheme.bodySmall, // Fallback
      ),
      // SizedBox(height: AppSpacing.lg),
      const SizedBox(height: 16),
      
      CustomInputField(
        label: 'Route Name',
        controller: _routeNameController,
        icon: Icons.route,
        hintText: 'e.g., Home to Office',
      ),
      // SizedBox(height: AppSpacing.lg),
      const SizedBox(height: 16),
      
      // Start Location
      Row(
        children: [
        Expanded(
          child: CustomInputField(
            label: 'From (Start Location)',
            controller: _startLocationController,
            icon: Icons.location_on,
            hintText: 'Enter start location',
          ),
        ),
        // SizedBox(width: AppSpacing.sm),
        const SizedBox(width: 8),
        SizedBox(
          // height: AppDimensions.buttonHeight,
          height: 50, // Fallback
          child: ElevatedButton(
            onPressed: _gettingLocation ? null : () => _useCurrentLocationFor(true),
            style: ElevatedButton.styleFrom(
            // backgroundColor: AppColors.primaryYellow,
            backgroundColor: Colors.yellow, // Fallback
            // padding: EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            padding: const EdgeInsets.symmetric(horizontal: 8), // Fallback
            ),
            child: _gettingLocation 
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black,),
                )
              // : Icon(Icons.my_location, color: AppColors.textDark),
              : const Icon(Icons.my_location, color: Colors.black), // Fallback
          ),
        ),
        ],
      ),
      // SizedBox(height: AppSpacing.lg),
      const SizedBox(height: 16),
      
      // End Location
      Row(
        children: [
        Expanded(
          child: CustomInputField(
            label: 'To (End Location)',
            controller: _endLocationController,
            icon: Icons.location_on,
            hintText: 'Enter destination',
          ),
        ),
        // SizedBox(width: AppSpacing.sm),
        const SizedBox(width: 8),
        SizedBox(
          // height: AppDimensions.buttonHeight,
          height: 50, // Fallback
          child: ElevatedButton(
            onPressed: _gettingLocation ? null : () => _useCurrentLocationFor(false),
            style: ElevatedButton.styleFrom(
            // backgroundColor: AppColors.primaryYellow,
            backgroundColor: Colors.yellow, // Fallback
            // padding: EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            padding: const EdgeInsets.symmetric(horizontal: 8), // Fallback
            ),
            child: _gettingLocation 
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black,),
                )
              // : Icon(Icons.my_location, color: AppColors.textDark),
              : const Icon(Icons.my_location, color: Colors.black), // Fallback
          ),
        ),
        ],
      ),
      // SizedBox(height: AppSpacing.lg),
      const SizedBox(height: 16),
      
      // Time selection
      Row(
        children: [
        Expanded(
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Text('Usual Start Time', style: AppTextStyles.bodyMedium.copyWith(fontWeight: FontWeight.w500)),
            Text('Usual Start Time', style: Theme.of(context).textTheme.bodyMedium), // Fallback
            // SizedBox(height: AppSpacing.sm),
            const SizedBox(height: 8),
            GestureDetector(
              onTap: () => _selectTime(_startTimeController, true), 
              child: Container(
              decoration: BoxDecoration(
                // border: Border.all(color: AppColors.borderGrey),
                border: Border.all(color: Colors.grey), // Fallback
                // borderRadius: BorderRadius.circular(AppBorderRadius.sm),
                borderRadius: BorderRadius.circular(8), // Fallback
              ),
              child: TextField(
                controller: _startTimeController,
                enabled: false,
                decoration: const InputDecoration(
                hintText: 'Select time',
                prefixIcon: Icon(Icons.access_time),
                border: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(
                  // horizontal: AppSpacing.md,
                  horizontal: 12, // Fallback
                  // vertical: AppSpacing.md,
                  vertical: 12, // Fallback
                ),
                ),
              ),
              ),
            ),
          ],
          ),
        ),
        // SizedBox(width: AppSpacing.md),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Text('Usual End Time', style: AppTextStyles.bodyMedium.copyWith(fontWeight: FontWeight.w500)),
            Text('Usual End Time', style: Theme.of(context).textTheme.bodyMedium), // Fallback
            // SizedBox(height: AppSpacing.sm),
            const SizedBox(height: 8),
            GestureDetector(
              onTap: () => _selectTime(_endTimeController, false), 
              child: Container(
              decoration: BoxDecoration(
                // border: Border.all(color: AppColors.borderGrey),
                border: Border.all(color: Colors.grey), // Fallback
                // borderRadius: BorderRadius.circular(AppBorderRadius.sm),
                borderRadius: BorderRadius.circular(8), // Fallback
              ),
              child: TextField(
                controller: _endTimeController,
                enabled: false,
                decoration: const InputDecoration(
                hintText: 'Select time',
                prefixIcon: Icon(Icons.access_time),
                border: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(
                  // horizontal: AppSpacing.md,
                  horizontal: 12, // Fallback
                  // vertical: AppSpacing.md,
                  vertical: 12, // Fallback
                ),
                ),
              ),
              ),
            ),
          ],
          ),
        ),
        ],
      ),
      
      // SizedBox(height: AppSpacing.lg),
      const SizedBox(height: 16),
      
      // Operating days
      // Text('Which days do you usually travel?', style: AppTextStyles.bodyMedium.copyWith(fontWeight: FontWeight.w500)),
      Text('Which days do you usually travel?', style: Theme.of(context).textTheme.bodyMedium), // Fallback
      // SizedBox(height: AppSpacing.sm),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: _weekDays.map((day) {
        final isSelected = _selectedDays.contains(day);
        return FilterChip(
          label: Text(day.substring(0, 3)),
          selected: isSelected,
          onSelected: (selected) {
            setState(() {
            if (selected) {
              _selectedDays.add(day);
            } else {
              _selectedDays.remove(day);
            }
            });
          },
          // selectedColor: AppColors.primaryYellow,
          selectedColor: Colors.yellow, // Fallback
          checkmarkColor: Colors.black87,
        );
        }).toList(),
      ),
      
      // SizedBox(height: AppSpacing.xxl),
      const SizedBox(height: 32),
      
      // Note about pickup points
      Container(
        // padding: EdgeInsets.all(AppSpacing.md),
        padding: const EdgeInsets.all(12), // Fallback
        decoration: BoxDecoration(
        // color: AppColors.primaryYellow.withOpacity(0.1),
        color: Colors.yellow.withOpacity(0.1), // Fallback
        // borderRadius: BorderRadius.circular(AppBorderRadius.sm),
        borderRadius: BorderRadius.circular(8), // Fallback
        // border: Border.all(color: AppColors.primaryYellow.withOpacity(0.3)),
        border: Border.all(color: Colors.yellow.withOpacity(0.3)), // Fallback
        ),
        child: Row(
        children: [
          // Icon(Icons.info, color: AppColors.primaryYellow),
          Icon(Icons.info, color: Colors.yellow.shade700), // Fallback
          // SizedBox(width: AppSpacing.sm),
          const SizedBox(width: 8),
          Expanded(
          child: Text(
            'You can add preferred pickup points along your route later from the map screen',
            // style: AppTextStyles.bodySmall.copyWith(
            // color: AppColors.textDark,
            // ),
            style: Theme.of(context).textTheme.bodySmall, // Fallback
          ),
          ),
        ],
        ),
      ),
      
      // SizedBox(height: AppSpacing.xxl),
      const SizedBox(height: 32),
      
      CustomButton(
        text: 'Complete Profile',
        onPressed: _saveProfile,
        isLoading: _isLoading,
      ),
      ],
    ),
    ),
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _vehicleController.dispose();
    _typeController.dispose();
    _seatController.dispose();
    _routeNameController.dispose();
    _startLocationController.dispose();
    _endLocationController.dispose();
    _startTimeController.dispose();
    _endTimeController.dispose();
    super.dispose();
  }
}
