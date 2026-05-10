import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:async';
import 'dart:math';
import '../constants.dart';
import '../widgets/status_card.dart';
import '../widgets/stat_card.dart';
import '../widgets/seat_counter_card.dart';
import '../widgets/daily_commute_card.dart';
import '../widgets/live_map_widget.dart';
import '../models/daily_route.dart';
import 'services/ride_service.dart';

class DriverHomeScreen extends StatefulWidget {
  @override
  _DriverHomeScreenState createState() => _DriverHomeScreenState();
}

class _DriverHomeScreenState extends State<DriverHomeScreen> {
  int _availableSeats = 4;
  int _totalSeats = 4;
  bool _isOnline = false;
  DailyRoute? _dailyRoute;
  Map<String, dynamic>? _driverProfile;
  final RideService _rideService = RideService();
  static const double _demoMumbaiLatitude = 19.21;
  static const double _demoMumbaiLongitude = 72.85;
  static const double _mapFallbackLatitude = 19.0760;
  static const double _mapFallbackLongitude = 72.8777;

  // Location and passenger states
  String _currentLocationName = "Fetching location...";
  Position? _currentPosition;
  bool _isLoadingLocation = true;
  List<Map<String, dynamic>> _nearbyPassengers = [];
  Map<String, dynamic>? _currentPassengerLocation;
  Map<String, dynamic>? _currentRide;
  StreamSubscription<List<Map<String, dynamic>>>? _rideRequestsSubscription;
  DateTime? _lastBeaconSyncAt;
  bool _isBeaconSyncInFlight = false;
  bool _isCompletingRide = false;
  final Set<String> _locallyAcceptedRideIds = {};
  bool _isSearchingPassengers = false;
  bool _hasAcceptedPassenger = false;
  String? _acceptedPassengerName; // This now holds the Passenger ID

  // ... (bus stop data remains unchanged)
  final List<Map<String, dynamic>> _busStops = [
    {
      'name': 'Borivali Station (East)',
      'Passenger name': 'Rahul Sharma',
      'latitude': 19.2288,
      'longitude': 72.8566,
      'type': 'Bus Stop',
    },
    {
      'name': 'Borivali Station (West)',
      'latitude': 19.2295,
      'longitude': 72.8410,
      'type': 'Bus Stop',
    },
    {
      'name': 'Kandivali Station (West)',
      'latitude': 19.2085,
      'longitude': 72.8435,
      'type': 'Bus Stop',
    },
    {
      'name': 'Dahisar Station (East)',
      'latitude': 19.2542,
      'longitude': 72.8627,
      'type': 'Bus Stop',
    },
    {
      'name': 'Dahisar Check Naka',
      'Passenger name': 'Priya Mehta',
      'latitude': 19.2722,
      'longitude': 72.8495,
      'type': 'Bus Stop',
    },
    {
      'name': 'Omkareshwar Mandir',
      'latitude': 19.2302,
      'longitude': 72.8481,
      'type': 'Bus Stop',
    },
    {
      'name': 'Dahanukar Wadi',
      'latitude': 19.2084,
      'longitude': 72.8375,
      'type': 'Bus Stop',
    },
  ];

  // ... (driver review data fixed to use 'passengerId')
  final List<Map<String, dynamic>> _driverReviews = [
    {
      'passengerId': '#145P',
      'rating': 5,
      'comment': 'Very punctual and safe driver. Comfortable ride!',
      'date': DateTime.now().subtract(Duration(days: 2)),
    },
    {
      'passengerId': '#201P',
      'rating': 4,
      'comment': 'Good driver, but music was a bit loud.',
      'date': DateTime.now().subtract(Duration(days: 5)),
    },
    {
      'passengerId': '#338P',
      'rating': 5,
      'comment': 'Excellent service! Will book again.',
      'date': DateTime.now().subtract(Duration(days: 7)),
    },
    {
      'passengerId': '#492P',
      'rating': 4,
      'comment': 'Professional and courteous driver.',
      'date': DateTime.now().subtract(Duration(days: 10)),
    },
  ];

  @override
  void initState() {
    super.initState();
    _getCurrentLocation();
    _loadSeatCounterFromHardware();
    // Add a small delay to ensure profile data is loaded before jumping to map
    Future.delayed(Duration(seconds: 1), () {
      _checkActiveRide();
    });
  }

  @override
  void dispose() {
    _rideRequestsSubscription?.cancel();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != null) {
      final args = route.settings.arguments;
      if (args is Map<String, dynamic>) {
        setState(() {
          if (args['dailyRoute'] != null) {
            _dailyRoute = DailyRoute.fromJson(
              Map<String, dynamic>.from(args['dailyRoute']),
            );
          } else {
            _dailyRoute = null;
          }
          _driverProfile = args['driverProfile'] as Map<String, dynamic>?;
          if (_driverProfile != null) {
            _totalSeats = _driverProfile!['seat_capacity'] ?? 4;
            _loadSeatCounterFromHardware();
          }
        });
      }
    }
  }

  void _checkActiveRide() async {
    final driverId = Supabase.instance.client.auth.currentUser?.id;
    if (driverId == null) return;
    if (!_isOnline) return;
    if (!mounted) return;
    final routeName = ModalRoute.of(context)?.settings.name;
    if (routeName == '/profile-setup' || routeName == '/editDailyCommute') {
      return;
    }

    final rides = await Supabase.instance.client
        .from('rides')
        .select()
        .eq('driver_id', driverId)
        .eq('status', 'active');

    if (!mounted || rides.isEmpty) return;

    _setCurrentRide(_rideToPassenger(Map<String, dynamic>.from(rides.first)));
  }

  double _coordinateOrFallback(dynamic value, double fallback) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? fallback;
  }

  Map<String, dynamic> _rideToPassenger(Map<String, dynamic> ride) {
    return {
      'id': ride['id'],
      'name': ride['passenger_name'] ?? 'New Passenger',
      'origin': ride['origin'] ?? 'Origin Not Specified',
      'destination': ride['destination'] ?? 'Destination Not Specified',
      'originLatitude': _coordinateOrFallback(
        ride['start_location_lat'],
        _demoMumbaiLatitude,
      ),
      'originLongitude': _coordinateOrFallback(
        ride['start_location_lng'],
        _demoMumbaiLongitude,
      ),
      'latitude': _coordinateOrFallback(
        ride['start_location_lat'],
        _demoMumbaiLatitude,
      ),
      'longitude': _coordinateOrFallback(
        ride['start_location_lng'],
        _demoMumbaiLongitude,
      ),
      'phone': ride['passenger_phone'] ?? 'N/A',
      'rating': 4.8,
      'requestTime':
          DateTime.tryParse(ride['created_at']?.toString() ?? '') ??
          DateTime.now(),
    };
  }

  void _setCurrentRide(Map<String, dynamic>? ride) {
    setState(() {
      _currentRide = ride;
      _hasAcceptedPassenger = ride != null;
      _acceptedPassengerName = ride?['id']?.toString();
      _currentPassengerLocation = ride == null
          ? null
          : {
              'id': ride['id'],
              'origin': ride['origin'] ?? ride['pickup'] ?? 'Origin',
              'pickup': ride['origin'] ?? ride['pickup'] ?? 'Origin',
              'latitude': _coordinateOrFallback(
                ride['originLatitude'] ?? ride['latitude'],
                _demoMumbaiLatitude,
              ),
              'longitude': _coordinateOrFallback(
                ride['originLongitude'] ?? ride['longitude'],
                _demoMumbaiLongitude,
              ),
            };
    });
  }

  void _handleDriverLocationUpdate(Position position) {
    if (!mounted) return;
    setState(() => _currentPosition = position);
    _syncDriverLocation(position);
  }

  Future<void> _syncDriverLocation(Position position) async {
    final rideId = _currentRide?['id']?.toString();
    if (rideId == null || _isBeaconSyncInFlight) {
      return;
    }

    final now = DateTime.now();
    if (_lastBeaconSyncAt != null &&
        now.difference(_lastBeaconSyncAt!) < const Duration(seconds: 5)) {
      return;
    }

    _lastBeaconSyncAt = now;
    _isBeaconSyncInFlight = true;
    try {
      await _rideService.updateRideLocation(
        rideId,
        latitude: position.latitude,
        longitude: position.longitude,
      );
    } catch (e) {
      debugPrint('Driver beacon sync failed: $e');
    } finally {
      _isBeaconSyncInFlight = false;
    }
  }

  Future<void> _completeCurrentRide() async {
    final rideId = _currentRide?['id']?.toString();
    if (rideId == null || _isCompletingRide) {
      return;
    }

    setState(() => _isCompletingRide = true);
    try {
      await _rideService.completeRide(rideId);
      if (!mounted) return;
      _setCurrentRide(null);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Trip completed')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Failed to complete trip: $e')));
    } finally {
      if (mounted) {
        setState(() => _isCompletingRide = false);
      }
    }
  }

  // Calculate distance between two points in kilometers
  double _calculateDistance(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const double earthRadius = 6371;
    double dLat = _degreesToRadians(lat2 - lat1);
    double dLon = _degreesToRadians(lon2 - lon1);

    double a =
        sin(dLat / 2) * sin(dLat / 2) +
        cos(_degreesToRadians(lat1)) *
            cos(_degreesToRadians(lat2)) *
            sin(dLon / 2) *
            sin(dLon / 2);
    double c = 2 * atan2(sqrt(a), sqrt(1 - a));

    return earthRadius * c;
  }

  double _degreesToRadians(double degrees) {
    return degrees * (pi / 180);
  }

  Future<void> _getCurrentLocation() async {
    try {
      setState(() => _isLoadingLocation = true);

      // Fixed coordinates for the demo map in Mumbai.
      double lat = _demoMumbaiLatitude;
      double long = _demoMumbaiLongitude;

      Position position = Position(
        latitude: lat,
        longitude: long,
        timestamp: DateTime.now(),
        accuracy: 0.0, // Horizontal accuracy in meters
        altitude: 0.0, // Altitude in meters
        altitudeAccuracy: 0.0, // REQUIRED: Altitude accuracy in meters
        heading: 0.0, // Device heading in degrees
        headingAccuracy: 0.0, // REQUIRED: Heading accuracy in degrees
        speed: 0.0, // Speed in m/s
        speedAccuracy: 0.0, // Speed accuracy in m/s
      );

      setState(() => _currentPosition = position);

      // Set fixed location name
      String address = "Mumbai Demo Location";

      setState(() {
        _currentLocationName = address;
        _isLoadingLocation = false;
      });
    } catch (e) {
      setState(() {
        _currentLocationName = "Unable to get location";
        _isLoadingLocation = false;
      });
      print("Error setting location: $e");
    }
  }

  void _updateSeats(int newSeats) {
    setState(() => _availableSeats = newSeats);
    _syncSeatCounterToHardware(_totalSeats - newSeats);
  }

  void _toggleOnlineStatus(bool isOnline) {
    setState(() => _isOnline = isOnline);
    _saveOnlineStatus(isOnline);

    if (!isOnline) {
      _rideRequestsSubscription?.cancel();
      _rideRequestsSubscription = null;
      setState(() {
        _isSearchingPassengers = false;
        _nearbyPassengers = [];
        if (_currentRide == null) {
          _hasAcceptedPassenger = false;
          _acceptedPassengerName = null;
          _currentPassengerLocation = null;
        }
      });
      return;
    }

    _checkActiveRide();
  }

  Future<void> _saveOnlineStatus(bool isOnline) async {
    final driverId = Supabase.instance.client.auth.currentUser?.id;
    if (driverId == null) return;

    try {
      await Supabase.instance.client
          .from('drivers')
          .update({'is_online': isOnline})
          .eq('id', driverId);
      debugPrint('Online status saved: $isOnline');
    } catch (e) {
      debugPrint('Error saving online status: $e');
    }
  }

  Future<List<String>> _resolveDriverTaxiIds() async {
    final taxiIds = <String>{};

    void addCandidate(dynamic value) {
      final candidate = value?.toString().trim();
      if (candidate != null && candidate.isNotEmpty) {
        taxiIds.add(candidate);
      }
    }

    addCandidate(_driverProfile?['taxi_id']);
    addCandidate(_driverProfile?['vehicle_number']);

    final userId = Supabase.instance.client.auth.currentUser?.id;
    addCandidate(userId);

    if (userId != null) {
      try {
        final driverRow = await Supabase.instance.client
            .from('drivers')
            .select('id, vehicle_number')
            .eq('id', userId)
            .maybeSingle();

        if (driverRow != null) {
          addCandidate(driverRow['id']);
          addCandidate(driverRow['vehicle_number']);
        }
      } catch (e) {
        debugPrint('Unable to resolve driver taxi ids: $e');
      }
    }

    return taxiIds.toList();
  }

  int _occupiedSeatsFromHardwareRow(Map<String, dynamic> row) {
    final seats = [row['seat1'], row['seat2'], row['seat3'], row['seat4']];
    return seats.where((seat) => seat == true).length;
  }

  Future<void> _loadSeatCounterFromHardware() async {
    final taxiIds = await _resolveDriverTaxiIds();
    if (taxiIds.isEmpty || !mounted) return;

    for (final taxiId in taxiIds) {
      try {
        final hardwareRow = await Supabase.instance.client
            .from('taxi_hardware_live')
            .select('seat1, seat2, seat3, seat4')
            .eq('taxi_id', taxiId)
            .maybeSingle();

        if (hardwareRow != null) {
          final occupiedSeats = _occupiedSeatsFromHardwareRow(hardwareRow);
          final availableSeats = (_totalSeats - occupiedSeats).clamp(0, _totalSeats);
          if (!mounted) return;

          setState(() {
            _availableSeats = availableSeats;
          });
          return;
        }
      } catch (e) {
        debugPrint('Seat load failed for taxi_id=$taxiId: $e');
      }
    }
  }

  Future<void> _syncSeatCounterToHardware(int passengerCount) async {
    final normalizedPassengerCount = passengerCount.clamp(0, 4);
    final taxiIds = await _resolveDriverTaxiIds();

    if (taxiIds.isEmpty) {
      debugPrint('Seat sync skipped: no taxi_id candidates available.');
      return;
    }

    final payload = {
      'seat1': normalizedPassengerCount >= 1,
      'seat2': normalizedPassengerCount >= 2,
      'seat3': normalizedPassengerCount >= 3,
      'seat4': normalizedPassengerCount >= 4,
      'last_update': DateTime.now().toIso8601String(),
    };

    for (final taxiId in taxiIds) {
      try {
        final updatedRows = await Supabase.instance.client
            .from('taxi_hardware_live')
            .update(payload)
            .eq('taxi_id', taxiId)
            .select('taxi_id');

        if (updatedRows.isNotEmpty) {
          return;
        }
      } catch (e) {
        debugPrint('Seat sync failed for taxi_id=$taxiId: $e');
      }
    }

    debugPrint('Seat sync skipped: no existing taxi_hardware_live row matched.');
  }

  void _editDailyCommute() {
    Navigator.pushNamed(
      context,
      '/editDailyCommute',
      arguments: {'dailyRoute': _dailyRoute, 'driverProfile': _driverProfile},
    );
  }

  void _findPassengers() {
    if (_currentRide != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('You already have an active ride')),
      );
      return;
    }

    setState(() => _isSearchingPassengers = true);
    _rideRequestsSubscription?.cancel();

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Searching for nearby passengers...')),
    );

    debugPrint('FindPassengers: Starting search for available rides');
    _rideRequestsSubscription = _rideService.watchAvailableRides().listen(
      (rides) {
        debugPrint('FindPassengers: Received ${rides.length} rides from stream');
        if (!mounted) {
          debugPrint('FindPassengers: Widget not mounted, ignoring update');
          return;
        }
        if (_currentRide != null) {
          debugPrint('FindPassengers: Already have an active ride, ignoring');
          return;
        }

        final validRides = rides.where((r) {
          final id = r['id']?.toString();
          final isValid = id != null && !_locallyAcceptedRideIds.contains(id);
          debugPrint('FindPassengers: Ride $id - valid: $isValid');
          return isValid;
        }).toList();

        debugPrint('FindPassengers: Found ${validRides.length} valid rides to show');

        if (validRides.isNotEmpty) {
          setState(() {
            _isSearchingPassengers = false;
            _nearbyPassengers = validRides
                .map(
                  (ride) => {
                    'id': ride['id'],
                    'name': ride['passenger_name'] ?? 'New Request',
                    'origin': ride['origin'] ?? 'Origin Not Specified',
                    'destination': ride['destination'] ?? 'Destination Not Specified',
                    'originLatitude': _coordinateOrFallback(
                      ride['start_location_lat'],
                      _demoMumbaiLatitude,
                    ),
                    'originLongitude': _coordinateOrFallback(
                      ride['start_location_lng'],
                      _demoMumbaiLongitude,
                    ),
                    'latitude': _coordinateOrFallback(
                      ride['start_location_lat'],
                      _demoMumbaiLatitude,
                    ),
                    'longitude': _coordinateOrFallback(
                      ride['start_location_lng'],
                      _demoMumbaiLongitude,
                    ),
                    'phone': ride['passenger_phone'] ?? 'N/A',
                    'rating': 4.8,
                    'requestTime':
                        DateTime.tryParse(
                          ride['created_at']?.toString() ?? '',
                        ) ??
                        DateTime.now(),
                  },
                )
                .toList();
          });

          if (_nearbyPassengers.isNotEmpty) {
            debugPrint('FindPassengers: Showing passenger requests modal');
            _showPassengerRequests();
          }
        } else {
          setState(() {
            _isSearchingPassengers = false;
            _nearbyPassengers = [];
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('No passengers found nearby')),
          );
        }
      },
      onError: (error) {
        if (mounted) {
          setState(() => _isSearchingPassengers = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error searching for passengers: $error')),
          );
        }
        debugPrint('FindPassengers Stream Error: $error');
      },
    );
  }

  // Show passenger requests popup
  void _showPassengerRequests() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.7,
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Passenger Requests',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: Icon(Icons.close),
                ),
              ],
            ),
            // SHOW THE ACCEPTED PASSENGER AT THE TOP
            if (_hasAcceptedPassenger && _acceptedPassengerName != null)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Card(
                    color: Colors.green[50],
                    child: ListTile(
                      // --- Display the stored Passenger ID
                      title: Text(
                        'Accepted Passenger ID: $_acceptedPassengerName',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Text(
                        'You can now see their location on the map.',
                      ),
                      trailing: Icon(Icons.check_circle, color: Colors.green),
                    ),
                  ),
                  SizedBox(height: 16),
                  Text(
                    'Incoming Requests:',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ],
              ),

            Text(
              '${_nearbyPassengers.length} passengers within 3km',
              style: TextStyle(color: Colors.grey[600]),
            ),
            SizedBox(height: 16),
            Expanded(
              child: ListView.builder(
                itemCount: _nearbyPassengers.length,
                itemBuilder: (context, index) {
                  final passenger = _nearbyPassengers[index];
                  final distance = _calculateDistance(
                    _currentPosition!.latitude,
                    _currentPosition!.longitude,
                    passenger['latitude'],
                    passenger['longitude'],
                  );
                  final estimatedTime = (distance * 3)
                      .toInt(); // Rough estimate

                  return Card(
                    margin: EdgeInsets.only(bottom: 12),
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                // --- Display Passenger 'id'
                                '${passenger['name']}',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Row(
                                children: [
                                  Icon(
                                    Icons.star,
                                    color: Colors.amber,
                                    size: 16,
                                  ),
                                  Text(' ${passenger['rating']}'),
                                ],
                              ),
                            ],
                          ),
                          SizedBox(height: 8),
                          Row(
                            children: [
                              Icon(
                                Icons.location_on,
                                color: Colors.green,
                                size: 16,
                              ),
                              SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  passenger['origin'] ?? 'Origin Not Specified',
                                ),
                              ),
                            ],
                          ),
                          Row(
                            children: [
                              Icon(Icons.flag, color: Colors.red, size: 16),
                              SizedBox(width: 4),
                              Expanded(child: Text(passenger['destination'])),
                            ],
                          ),
                          SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                '${distance.toStringAsFixed(1)}km ${estimatedTime}min',
                                style: TextStyle(color: Colors.grey[600]),
                              ),
                              Text(
                                '${DateTime.now().difference(passenger['requestTime']).inMinutes}m ago',
                                style: TextStyle(color: Colors.grey[600]),
                              ),
                            ],
                          ),
                          SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () => _declinePassenger(passenger),
                                  icon: Icon(Icons.close, size: 16),
                                  label: Text('Decline'),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: Colors.red,
                                    side: BorderSide(color: Colors.red),
                                  ),
                                ),
                              ),
                              SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () =>
                                      _callPassenger(passenger['phone']),
                                  icon: Icon(Icons.phone, size: 16),
                                  label: Text('Call'),
                                ),
                              ),
                              SizedBox(width: 8),
                              Expanded(
                                child: ElevatedButton.icon(
                                  onPressed: () => _acceptPassenger(passenger),
                                  icon: Icon(Icons.check, size: 16),
                                  label: Text('Accept'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.primaryYellow,
                                    foregroundColor: Colors.black87,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _callPassenger(String phone) {
    // TODO: Implement actual phone calling
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Calling $phone...')));
  }

  Future<void> _acceptPassenger(Map<String, dynamic> passenger) async {
    final passengerId = passenger['id']?.toString() ?? 'Passenger';
    final latitude = _coordinateOrFallback(
      passenger['originLatitude'] ?? passenger['latitude'],
      _demoMumbaiLatitude,
    );
    final longitude = _coordinateOrFallback(
      passenger['originLongitude'] ?? passenger['longitude'],
      _demoMumbaiLongitude,
    );

    final accepted = await _rideService.acceptRide(passengerId);
    if (!mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    if (!accepted) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Failed to accept ride')),
      );
      return;
    }

    _locallyAcceptedRideIds.add(passengerId);
    _nearbyPassengers.removeWhere(
      (nearbyPassenger) => nearbyPassenger['id']?.toString() == passengerId,
    );
    _setCurrentRide({
      ...passenger,
      'id': passengerId,
      'originLatitude': latitude,
      'originLongitude': longitude,
      'latitude': latitude,
      'longitude': longitude,
    });
    setState(() => _isSearchingPassengers = false);

    Navigator.pop(context);
    messenger.showSnackBar(const SnackBar(content: Text('Ride accepted')));
  }

  void _declinePassenger(Map<String, dynamic> passenger) {
    setState(() {
      _nearbyPassengers.remove(passenger);
    });
    Navigator.pop(context);
    if (_nearbyPassengers.isNotEmpty) {
      Future.delayed(Duration(seconds: 1), () {
        _showPassengerRequests();
      });
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("No more passengers nearby.")),
      );
    }
  }

  // ... (rest of the methods remain unchanged)
  void _showNearbyBusStops() {
    if (_currentPosition == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text("Getting your location...")));
      return;
    }

    List<Map<String, dynamic>> nearbyStops = _busStops.where((stop) {
      double distance = _calculateDistance(
        _currentPosition!.latitude,
        _currentPosition!.longitude,
        stop['latitude'],
        stop['longitude'],
      );
      return distance <= 3.0;
    }).toList();

    // Sort by distance
    nearbyStops.sort((a, b) {
      double distanceA = _calculateDistance(
        _currentPosition!.latitude,
        _currentPosition!.longitude,
        a['latitude'],
        a['longitude'],
      );
      double distanceB = _calculateDistance(
        _currentPosition!.latitude,
        _currentPosition!.longitude,
        b['latitude'],
        b['longitude'],
      );
      return distanceA.compareTo(distanceB);
    });

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.6,
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Nearby Bus Stops',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: Icon(Icons.close),
                ),
              ],
            ),
            Text(
              '${nearbyStops.length} stops within 3km',
              style: TextStyle(color: Colors.grey[600]),
            ),
            SizedBox(height: 16),
            Expanded(
              child: nearbyStops.isEmpty
                  ? Center(child: Text('No bus stops found within 3km'))
                  : ListView.builder(
                      itemCount: nearbyStops.length,
                      itemBuilder: (context, index) {
                        final stop = nearbyStops[index];
                        final distance = _calculateDistance(
                          _currentPosition!.latitude,
                          _currentPosition!.longitude,
                          stop['latitude'],
                          stop['longitude'],
                        );

                        return Card(
                          margin: EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            leading: Icon(
                              Icons.directions_bus,
                              color: AppColors.primaryYellow,
                            ),
                            title: Text(
                              stop['name'],
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: Text(
                              '${stop['type']} ${distance.toStringAsFixed(1)}km away',
                            ),
                            trailing: IconButton(
                              icon: Icon(Icons.navigation),
                              onPressed: () {
                                Navigator.pop(context);
                                // This will be handled by the live map widget
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Showing ${stop['name']} on map',
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  // Show driver reviews
  void _showDriverReviews() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.7,
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Your Reviews',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: Icon(Icons.close),
                ),
              ],
            ),
            Row(
              children: [
                Icon(Icons.star, color: Colors.amber),
                SizedBox(width: 4),
                Text(
                  '4.8 Average Rating',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
                Text(' (${_driverReviews.length} reviews)'),
              ],
            ),
            SizedBox(height: 16),
            Expanded(
              child: ListView.builder(
                itemCount: _driverReviews.length,
                itemBuilder: (context, index) {
                  final review = _driverReviews[index];
                  return Card(
                    margin: EdgeInsets.only(bottom: 12),
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              // --- FIX 1: Use 'passengerId' instead of 'passengerName'
                              Text(
                                review['passengerId'],
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                              Row(
                                children: List.generate(5, (i) {
                                  return Icon(
                                    Icons.star,
                                    size: 16,
                                    color: i < review['rating']
                                        ? Colors.amber
                                        : Colors.grey[300],
                                  );
                                }),
                              ),
                            ],
                          ),
                          SizedBox(height: 8),
                          Text(review['comment']),
                          SizedBox(height: 8),
                          Text(
                            '${DateTime.now().difference(review['date']).inDays} days ago',
                            style: TextStyle(
                              color: Colors.grey[600],
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Position _effectiveMapDriverPosition() {
    final position = _currentPosition;
    if (position == null ||
        ((position.latitude == 0.0) && (position.longitude == 0.0))) {
      debugPrint('Driver Location: $_mapFallbackLatitude, $_mapFallbackLongitude');
      return Position(
        latitude: _mapFallbackLatitude,
        longitude: _mapFallbackLongitude,
        timestamp: DateTime.now(),
        accuracy: 0.0,
        altitude: 0.0,
        altitudeAccuracy: 0.0,
        heading: 0.0,
        headingAccuracy: 0.0,
        speed: 0.0,
        speedAccuracy: 0.0,
      );
    }

    debugPrint('Driver Location: ${position.latitude}, ${position.longitude}');
    return position;
  }

  Widget _buildCurrentLocationCard() {
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.sm,
      ),
      child: Container(
        padding: EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: Colors.grey[100],
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(Icons.location_on, color: AppColors.primaryYellow),
            SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Current Location',
                    style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                  ),
                  _isLoadingLocation
                      ? Row(
                          children: [
                            SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            SizedBox(width: 8),
                            Text('Getting location...'),
                          ],
                        )
                      : Text(
                          _currentLocationName,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ],
              ),
            ),
            IconButton(icon: Icon(Icons.refresh), onPressed: _getCurrentLocation),
          ],
        ),
      ),
    );
  }

  Widget _buildActionButtons() {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: (_isSearchingPassengers || _currentRide != null)
                      ? null
                      : _findPassengers,
                  icon: _isSearchingPassengers
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(Icons.person_search),
                  label: Text(
                    _isSearchingPassengers
                        ? "Searching..."
                        : _currentRide != null
                        ? "Trip Active"
                        : "Find Passengers",
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryYellow,
                    foregroundColor: Colors.black87,
                    padding: EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _showNearbyBusStops,
                  icon: Icon(Icons.directions_bus),
                  label: Text("Nearby Bus Stops"),
                ),
              ),
              SizedBox(width: AppSpacing.sm),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _showDriverReviews,
                  icon: Icon(Icons.rate_review),
                  label: Text("Read Reviews"),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatsSection() {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: Row(
        children: [
          Expanded(
            child: StatCard(
              title: 'Rating',
              value: '4.8',
              icon: Icons.star,
              color: AppColors.warningOrange,
            ),
          ),
          SizedBox(width: AppSpacing.md),
          Expanded(
            child: StatCard(
              title: 'Points',
              value: '1,250',
              icon: Icons.diamond,
              color: AppColors.infoBlue,
            ),
          ),
        ],
      ),
    );
  }

  List<Map<String, dynamic>> _getDemoPassengers() {
    return [
      {
        'id': 'demo_1',
        'latitude': 19.2150,
        'longitude': 72.8600,
        'name': 'Demo Passenger 1',
      },
      {
        'id': 'demo_2',
        'latitude': 19.2250,
        'longitude': 72.8700,
        'name': 'Demo Passenger 2',
      },
      {
        'id': 'demo_3',
        'latitude': 19.2000,
        'longitude': 72.8500,
        'name': 'Demo Passenger 3',
      },
      {
        'id': 'demo_4',
        'latitude': 19.2300,
        'longitude': 72.8400,
        'name': 'Demo Passenger 4',
      },
    ];
  }

  Widget _buildNearbyPassengersMap() {
    final passengerCount = _nearbyPassengers.length;
    final driverPosition = _effectiveMapDriverPosition();

    final passengersToDisplay = passengerCount > 0
        ? _nearbyPassengers.map((passenger) {
            return {
              'id': passenger['id'],
              'latitude': _coordinateOrFallback(
                passenger['originLatitude'] ?? passenger['latitude'],
                _demoMumbaiLatitude,
              ),
              'longitude': _coordinateOrFallback(
                passenger['originLongitude'] ?? passenger['longitude'],
                _demoMumbaiLongitude,
              ),
              'name': passenger['name'] ?? 'Passenger',
            };
          }).toList()
        : _getDemoPassengers();

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: SizedBox(
        height: 300,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Stack(
            children: [
              LiveMapWidget(
                dailyRoute: null,
                onLocationUpdate: _handleDriverLocationUpdate,
                passengerLocation: null,
                busStops: null,
                allPassengers: passengersToDisplay,
                currentDriverPosition: driverPosition,
              ),
              if (passengerCount == 0)
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [
                          Colors.black87,
                          Colors.black54,
                          Colors.transparent,
                        ],
                      ),
                    ),
                    padding: EdgeInsets.all(AppSpacing.md),
                    child: Text(
                      'Demo map - Click "Find Passengers" to search',
                      style: AppTextStyles.bodySmall.copyWith(
                        color: Colors.white,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMapPlaceholder() {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: SizedBox(
        height: 300,
        child: Container(
          decoration: BoxDecoration(
            color: Colors.grey[100],
            borderRadius: BorderRadius.circular(8),
          ),
          alignment: Alignment.center,
          padding: EdgeInsets.all(AppSpacing.lg),
          child: Text(
            'Accept a ride to start live navigation.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.grey[700],
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActiveRideSummary() {
    if (_currentRide == null) {
      return SizedBox.shrink();
    }

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: Colors.grey[100],
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _currentRide!['name']?.toString() ?? 'Active Ride',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            SizedBox(height: AppSpacing.xs),
            Text(_currentRide!['origin']?.toString() ?? 'Origin Not Specified'),
            SizedBox(height: 4),
            Text(
              _currentRide!['destination']?.toString() ??
                  'Destination Not Specified',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCompleteTripButton() {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          onPressed: _isCompletingRide ? null : _completeCurrentRide,
          icon: _isCompletingRide
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(Icons.check_circle_outline),
          label: Text(_isCompletingRide ? 'Completing...' : 'Complete Trip'),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primaryYellow,
            foregroundColor: Colors.black87,
            padding: EdgeInsets.symmetric(vertical: 12),
          ),
        ),
      ),
    );
  }

  Widget _buildDriverDetailsContent({required bool includeMapPlaceholder}) {
    return Column(
      children: [
        StatusCard(isOnline: _isOnline, onToggle: _toggleOnlineStatus),
        _buildCurrentLocationCard(),
        _buildActionButtons(),
        SizedBox(height: AppSpacing.lg),
        _buildStatsSection(),
        SizedBox(height: AppSpacing.lg),
        if (_dailyRoute != null)
          DailyCommuteCard(
            dailyRoute: _dailyRoute!,
            onEdit: _editDailyCommute,
          ),
        if (_dailyRoute != null) SizedBox(height: AppSpacing.lg),
        SeatCounterCard(
          availableSeats: _availableSeats,
          totalSeats: _totalSeats,
          onSeatsChanged: _updateSeats,
        ),
        SizedBox(height: AppSpacing.lg),
        if (includeMapPlaceholder) _buildNearbyPassengersMap(),
        SizedBox(height: AppSpacing.lg),
        if (includeMapPlaceholder) _buildMapPlaceholder(),
        if (_currentRide != null) _buildActiveRideSummary(),
        if (_currentRide != null) SizedBox(height: AppSpacing.md),
        if (_currentRide != null) _buildCompleteTripButton(),
        SizedBox(height: AppSpacing.xl),
      ],
    );
  }

  Widget _buildActiveRideMap() {
    final driverPosition = _effectiveMapDriverPosition();
    final passengerLocation = {
      ...?_currentPassengerLocation,
      'latitude': _coordinateOrFallback(
        _currentPassengerLocation?['latitude'],
        _mapFallbackLatitude,
      ),
      'longitude': _coordinateOrFallback(
        _currentPassengerLocation?['longitude'],
        _mapFallbackLongitude,
      ),
      'origin': _currentPassengerLocation?['origin'] ?? 'Origin',
    };

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.sm,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox.expand(
          child: LiveMapWidget(
            dailyRoute: _dailyRoute,
            onLocationUpdate: _handleDriverLocationUpdate,
            passengerLocation: passengerLocation,
            busStops: null,
            allPassengers: null,
            currentDriverPosition: driverPosition,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final body = _currentRide == null
        ? SingleChildScrollView(
            child: _buildDriverDetailsContent(includeMapPlaceholder: true),
          )
        : Column(
            children: [
              Expanded(flex: 5, child: _buildActiveRideMap()),
              Expanded(
                flex: 4,
                child: SingleChildScrollView(
                  child: _buildDriverDetailsContent(includeMapPlaceholder: false),
                ),
              ),
            ],
          );

    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        backgroundColor: AppColors.primaryYellow,
        elevation: 0,
        centerTitle: true,
        title: Container(
          width: 120,
          height: 40,
          child: Image.asset('assets/taxigo_logo.png', fit: BoxFit.contain),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.menu, color: Colors.black87),
            onPressed: () {},
          ),
        ],
      ),
      body: body,
    );
  }
}
