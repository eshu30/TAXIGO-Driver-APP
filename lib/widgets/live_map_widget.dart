// lib/widgets/live_map_widget.dart
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'dart:async';
import 'dart:math';

// --- ADDED IMPORTS ---
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
// ---------------------

import '../constants.dart';
import '../models/daily_route.dart';

const double _demoMumbaiLatitude = 19.0760;
const double _demoMumbaiLongitude = 72.8777;

class LiveMapWidget extends StatefulWidget {
  final DailyRoute? dailyRoute;
  final Function(Position)? onLocationUpdate;
  final Map<String, dynamic>? passengerLocation;
  final List<Map<String, dynamic>>? busStops;
  final List<Map<String, dynamic>>? allPassengers;
  final Position? currentDriverPosition;

  const LiveMapWidget({
    Key? key,
    this.dailyRoute,
    this.onLocationUpdate,
    this.passengerLocation,
    this.busStops,
    this.allPassengers,
    this.currentDriverPosition,
  }) : super(key: key);

  @override
  State<LiveMapWidget> createState() => _LiveMapWidgetState();
}

class _LiveMapWidgetState extends State<LiveMapWidget> {
  GoogleMapController? _mapController;
  Position? _currentPosition;
  StreamSubscription<Position>? _positionStream;
  final Set<Marker> _markers = {};
  final Set<Circle> _circles = {};
  final Set<Polyline> _polylines = {};
  bool _isLoading = true;
  String? _errorMessage;

  // Custom icons
  BitmapDescriptor? _taxiIcon;
  BitmapDescriptor? _passengerIcon;
  BitmapDescriptor? _busStationIcon;

  bool get _supportsInteractiveMap {
    if (kIsWeb) {
      return true;
    }

    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
  }

  @override
  void initState() {
    super.initState();
    _currentPosition = _demoMumbaiPosition();
    _isLoading = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _updateMarkers();
      }
    });
    _initializeLocation();
    _loadCustomMarkers();
  }

  @override
  void didUpdateWidget(LiveMapWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Keep markers fresh when demo/database coordinates arrive after first paint.
    if (widget.passengerLocation != oldWidget.passengerLocation ||
        widget.currentDriverPosition != oldWidget.currentDriverPosition ||
        widget.allPassengers != oldWidget.allPassengers ||
        widget.busStops != oldWidget.busStops) {
      _updateMarkers();
      _updateCamera(_effectiveDriverPosition());
    }
  }

  @override
  void dispose() {
    _positionStream?.cancel();
    _mapController?.dispose();
    super.dispose();
  }

  // Load custom icons for taxi, passenger, and bus stops
  Future<void> _loadCustomMarkers() async {
    try {
      // --- HERE ARE THE NEW SIZES ---
      // A good size for the main driver icon
      const int taxiWidth = 120;
      // A slightly smaller size for other icons
      const int passengerWidth = 90;
      const int busWidth = 80;

      // --- HERE IS THE NEW LOGIC ---
      // We use the resizing function, not fromAssetImage
      final taxiIcon = await getResizedMarkerIcon(
        'assets/taxibg.png',
        taxiWidth,
      );

      final passengerIcon = await getResizedMarkerIcon(
        'assets/passenger.png',
        passengerWidth,
      );

      final busStationIcon = await getResizedMarkerIcon(
        'assets/bus.png',
        busWidth,
      );

      if (mounted) {
        setState(() {
          _taxiIcon = taxiIcon;
          _passengerIcon = passengerIcon;
          _busStationIcon = busStationIcon;
        });
        _updateMarkers(); // This is perfect, updates the map
      }
    } catch (e) {
      print('Error loading custom markers: $e');
      // Fallback to default markers (your original logic)
      if (mounted) {
        _updateMarkers();
      }
    }
  }

  Position _demoMumbaiPosition() {
    return Position(
      latitude: _demoMumbaiLatitude,
      longitude: _demoMumbaiLongitude,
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

  Position _effectiveDriverPosition() {
    final position = widget.currentDriverPosition ?? _currentPosition;
    if (position == null ||
        ((position.latitude == 0.0) && (position.longitude == 0.0))) {
      return _demoMumbaiPosition();
    }
    return position;
  }

  double _coordinateOrFallback(dynamic value, double fallback) {
    final parsedValue = value is num
        ? value.toDouble()
        : double.tryParse(value?.toString() ?? '');
    if (parsedValue == null || parsedValue == 0.0) {
      return fallback;
    }
    return parsedValue;
  }

  void _useDemoLocation({String? reason}) {
    if (reason != null) {
      debugPrint(reason);
    }
    if (!mounted) return;

    setState(() {
      _currentPosition ??= _demoMumbaiPosition();
      _errorMessage = null;
      _isLoading = false;
    });
    _updateMarkers();
  }

  Future<void> _initializeLocation() async {
    try {
      debugPrint('LiveMapWidget: initializing driver location for Google Map.');
      final hasPermission = await _requestLocationPermission();
      if (!hasPermission) {
        _useDemoLocation(
          reason:
              'Using Mumbai demo location: location permission not granted.',
        );
        return;
      }

      if (!await Geolocator.isLocationServiceEnabled()) {
        _useDemoLocation(
          reason: 'Using Mumbai demo location: location services disabled.',
        );
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      ).timeout(const Duration(seconds: 3));
      setState(() {
        _currentPosition = position;
        _errorMessage = null;
        _isLoading = false;
      });

      _startLocationTracking();
      _updateMarkers();
    } catch (e) {
      _useDemoLocation(reason: 'Using Mumbai demo location: $e');
    }
  }

  Future<bool> _requestLocationPermission() async {
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) {
      return false;
    }
    return permission == LocationPermission.always ||
        permission == LocationPermission.whileInUse;
  }

  void _startLocationTracking() {
    _positionStream =
        Geolocator.getPositionStream(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 5,
          ),
        ).listen(
          (position) {
            if (!mounted) return;
            setState(() => _currentPosition = position);
            _updateCamera(position);
            _updateMarkers();
            widget.onLocationUpdate?.call(position);
          },
          onError: (error) {
            if (mounted) {
              setState(() => _errorMessage = 'Location tracking error: $error');
            }
          },
        );
  }

  void _updateCamera(Position position) {
    if (_mapController != null) {
      _mapController!.animateCamera(
        CameraUpdate.newLatLng(LatLng(position.latitude, position.longitude)),
      );
    }
  }

  void _centerOnUser() {
    final position = _effectiveDriverPosition();
    if (_mapController == null) return;

    _mapController!.animateCamera(
      CameraUpdate.newLatLngZoom(
        LatLng(position.latitude, position.longitude),
        16,
      ),
    );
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

  void _updateMarkers() {
    final markers = <Marker>{};
    final circles = <Circle>{};
    final polylines = <Polyline>{};

    final driverPosition = _effectiveDriverPosition();

    // Driver location with taxi icon
    markers.add(
      Marker(
        markerId: const MarkerId('driver_location'),
        position: LatLng(driverPosition.latitude, driverPosition.longitude),
        icon:
            _taxiIcon ??
            BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueBlue),
        infoWindow: InfoWindow(
          title: 'Your Location (Driver)',
          snippet:
              'Lat: ${driverPosition.latitude.toStringAsFixed(4)}, '
              'Lng: ${driverPosition.longitude.toStringAsFixed(4)}',
        ),
      ),
    );

    // 3km radius circle around driver
    circles.add(
      Circle(
        circleId: const CircleId('driver_3km_radius'),
        center: LatLng(driverPosition.latitude, driverPosition.longitude),
        radius: 3000, // 3km in meters
        fillColor: AppColors.primaryYellow.withOpacity(0.1),
        strokeColor: AppColors.primaryYellow.withOpacity(0.5),
        strokeWidth: 2,
      ),
    );

    // Show 3-4 passengers within 3km at bus stops
    if (widget.allPassengers != null) {
      final nearbyPassengers = widget.allPassengers!
          .where((passenger) {
            final passengerLat = _coordinateOrFallback(
              passenger['latitude'],
              _demoMumbaiLatitude,
            );
            final passengerLng = _coordinateOrFallback(
              passenger['longitude'],
              _demoMumbaiLongitude,
            );
            double distance = _calculateDistance(
              driverPosition.latitude,
              driverPosition.longitude,
              passengerLat,
              passengerLng,
            );
            return distance <= 3.0;
          })
          .take(4)
          .toList(); // Limit to 4 passengers

      for (int i = 0; i < nearbyPassengers.length; i++) {
        final passenger = nearbyPassengers[i];
        final passengerLat = _coordinateOrFallback(
          passenger['latitude'],
          _demoMumbaiLatitude,
        );
        final passengerLng = _coordinateOrFallback(
          passenger['longitude'],
          _demoMumbaiLongitude,
        );
        final distance = _calculateDistance(
          driverPosition.latitude,
          driverPosition.longitude,
          passengerLat,
          passengerLng,
        );

        markers.add(
          Marker(
            markerId: MarkerId('passenger_${passenger['id']}'),
            position: LatLng(passengerLat, passengerLng),
            icon:
                _passengerIcon ??
                BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
            infoWindow: InfoWindow(
              // Display ID for nearby passengers
              title: 'ID: ${passenger['id']}',
              snippet:
                  '${passenger['origin'] ?? 'Origin'} ${distance.toStringAsFixed(1)}km',
            ),
            onTap: () => _showRouteToPassenger(
              passengerLat,
              passengerLng,
              passenger['id'].toString(),
              distance,
            ),
          ),
        );
      }
    }

    // Currently selected passenger with route
    if (widget.passengerLocation != null) {
      final passengerLat = _coordinateOrFallback(
        widget.passengerLocation!['latitude'],
        _demoMumbaiLatitude,
      );
      final passengerLng = _coordinateOrFallback(
        widget.passengerLocation!['longitude'],
        _demoMumbaiLongitude,
      );
      // FIX 2.1: Use the 'id' and 'pickup' passed from the driver home screen
      final passengerId =
          widget.passengerLocation!['id']?.toString() ?? 'Selected Passenger';
      final passengerPickup =
          widget.passengerLocation!['origin']?.toString() ??
          widget.passengerLocation!['pickup']?.toString() ??
          'Origin';

      final distance = _calculateDistance(
        driverPosition.latitude,
        driverPosition.longitude,
        passengerLat,
        passengerLng,
      );

      markers.add(
        Marker(
          markerId: const MarkerId('selected_passenger'),
          position: LatLng(passengerLat, passengerLng),
          icon:
              _passengerIcon ??
              BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
          infoWindow: InfoWindow(
            // FIX 2.2: Display Passenger ID and Pickup Location clearly
            title: 'Pickup for ID: $passengerId',
            snippet: '$passengerPickup ${distance.toStringAsFixed(2)} km away',
          ),
        ),
      );

      // Navigation route to selected passenger
      polylines.add(
        Polyline(
          polylineId: const PolylineId('route_to_selected_passenger'),
          points: [
            LatLng(driverPosition.latitude, driverPosition.longitude),
            LatLng(passengerLat, passengerLng),
          ],
          color: AppColors.primaryYellow,
          width: 4,
          patterns: [PatternItem.dash(20), PatternItem.gap(10)],
        ),
      );
    }

    // Bus stops within 3km
    if (widget.busStops != null) {
      final nearbyBusStops = widget.busStops!.where((stop) {
        final stopLat = _coordinateOrFallback(
          stop['latitude'],
          _demoMumbaiLatitude,
        );
        final stopLng = _coordinateOrFallback(
          stop['longitude'],
          _demoMumbaiLongitude,
        );
        double distance = _calculateDistance(
          driverPosition.latitude,
          driverPosition.longitude,
          stopLat,
          stopLng,
        );
        return distance <= 3.0;
      }).toList();

      for (int i = 0; i < nearbyBusStops.length; i++) {
        final stop = nearbyBusStops[i];
        final stopLat = _coordinateOrFallback(
          stop['latitude'],
          _demoMumbaiLatitude,
        );
        final stopLng = _coordinateOrFallback(
          stop['longitude'],
          _demoMumbaiLongitude,
        );
        final distance = _calculateDistance(
          driverPosition.latitude,
          driverPosition.longitude,
          stopLat,
          stopLng,
        );

        markers.add(
          Marker(
            markerId: MarkerId('busstop_${stop['name']}'),
            position: LatLng(stopLat, stopLng),
            icon:
                _busStationIcon ??
                BitmapDescriptor.defaultMarkerWithHue(
                  BitmapDescriptor.hueAzure,
                ),
            infoWindow: InfoWindow(
              title: stop['name'],
              snippet: '${stop['type']} ${distance.toStringAsFixed(2)} km',
            ),
            onTap: () => _showBusStopNavigation({
              ...stop,
              'latitude': stopLat,
              'longitude': stopLng,
            }, distance),
          ),
        );

        // Small circles around bus stops
        circles.add(
          Circle(
            circleId: CircleId('busstop_circle_${stop['name']}'),
            center: LatLng(stopLat, stopLng),
            radius: 100,
            fillColor: Colors.lightBlue.withOpacity(0.2),
            strokeColor: Colors.lightBlue.withOpacity(0.7),
            strokeWidth: 1,
          ),
        );
      }
    }

    // Daily route markers (if any)
    if (widget.dailyRoute?.startLocation != null) {
      markers.add(
        Marker(
          markerId: const MarkerId('route_start'),
          position: LatLng(
            widget.dailyRoute!.startLocation!.latitude,
            widget.dailyRoute!.startLocation!.longitude,
          ),
          icon: BitmapDescriptor.defaultMarkerWithHue(
            BitmapDescriptor.hueOrange,
          ),
          infoWindow: InfoWindow(
            title: 'Start: ${widget.dailyRoute!.startLocationName}',
          ),
        ),
      );
    }

    if (widget.dailyRoute?.endLocation != null) {
      markers.add(
        Marker(
          markerId: const MarkerId('route_end'),
          position: LatLng(
            widget.dailyRoute!.endLocation!.latitude,
            widget.dailyRoute!.endLocation!.longitude,
          ),
          icon: BitmapDescriptor.defaultMarkerWithHue(
            BitmapDescriptor.hueMagenta,
          ),
          infoWindow: InfoWindow(
            title: 'End: ${widget.dailyRoute!.endLocationName}',
          ),
        ),
      );
    }

    setState(() {
      _markers
        ..clear()
        ..addAll(markers);
      _circles
        ..clear()
        ..addAll(circles);
      _polylines
        ..clear()
        ..addAll(polylines);
    });
  }

  void _openFullscreenMap() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => FullscreenMapScreen(
          rideId: widget.passengerLocation?['id']?.toString(),
          dailyRoute: widget.dailyRoute,
          passengerLocation: widget.passengerLocation,
          busStops: widget.busStops,
          allPassengers: widget.allPassengers,
          currentDriverPosition: _effectiveDriverPosition(),
          markers: _markers,
          circles: _circles,
          polylines: _polylines,
        ),
      ),
    );
  }

  void _showRouteToPassenger(
    double lat,
    double lng,
    String id,
    double distance,
  ) {
    final estimatedTime = (distance * 3)
        .toInt(); // Rough estimate: 3 minutes per km

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Navigate to Passenger ID: $id'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.route, color: AppColors.primaryYellow),
                SizedBox(width: 8),
                Text('Distance: ${distance.toStringAsFixed(1)} km'),
              ],
            ),
            SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.access_time, color: Colors.grey[600]),
                SizedBox(width: 8),
                Text('Estimated time: $estimatedTime minutes'),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.pop(context);
              _navigateToLocation(lat, lng);
            },
            icon: Icon(Icons.navigation),
            label: const Text('Show Route'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryYellow,
              foregroundColor: Colors.black87,
            ),
          ),
        ],
      ),
    );
  }

  void _showBusStopNavigation(Map<String, dynamic> stop, double distance) {
    final estimatedTime = (distance * 3).toInt();

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(stop['name']),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Type: ${stop['type']}'),
            SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.route, color: AppColors.primaryYellow),
                SizedBox(width: 8),
                Text('Distance: ${distance.toStringAsFixed(1)} km'),
              ],
            ),
            SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.access_time, color: Colors.grey[600]),
                SizedBox(width: 8),
                Text('Estimated time: $estimatedTime minutes'),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.pop(context);
              _navigateToLocation(stop['latitude'], stop['longitude']);
            },
            icon: Icon(Icons.navigation),
            label: const Text('Show Route'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryYellow,
              foregroundColor: Colors.black87,
            ),
          ),
        ],
      ),
    );
  }

  void _navigateToLocation(double lat, double lng) {
    final driverPosition = _effectiveDriverPosition();
    if (_mapController == null) return;

    // Show route polyline
    setState(() {
      _polylines.add(
        Polyline(
          polylineId: PolylineId(
            'navigation_route_${DateTime.now().millisecondsSinceEpoch}',
          ),
          points: [
            LatLng(driverPosition.latitude, driverPosition.longitude),
            LatLng(lat, lng),
          ],
          color: Colors.red,
          width: 4,
          patterns: [PatternItem.dash(15), PatternItem.gap(8)],
        ),
      );
    });

    // Fit both points in view
    final bounds = LatLngBounds(
      southwest: LatLng(
        min(driverPosition.latitude, lat),
        min(driverPosition.longitude, lng),
      ),
      northeast: LatLng(
        max(driverPosition.latitude, lat),
        max(driverPosition.longitude, lng),
      ),
    );

    _mapController!.animateCamera(CameraUpdate.newLatLngBounds(bounds, 100.0));

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Route displayed on map. Use GPS navigation for turn-by-turn directions.',
        ),
        duration: Duration(seconds: 3),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_supportsInteractiveMap) {
      return _UnsupportedMapPlaceholder(onRetry: _initializeLocation);
    }

    if (_isLoading) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Loading map...'),
          ],
        ),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error, size: 48, color: Colors.red),
            SizedBox(height: 16),
            Text(_errorMessage!),
            SizedBox(height: 16),
            ElevatedButton(
              onPressed: _initializeLocation,
              child: Text('Retry'),
            ),
          ],
        ),
      );
    }

    final driverPosition = _effectiveDriverPosition();

    return Stack(
      children: [
        Positioned.fill(
          child: GoogleMap(
            initialCameraPosition: CameraPosition(
              target: LatLng(driverPosition.latitude, driverPosition.longitude),
              zoom: 14,
            ),
            onMapCreated: (controller) {
              debugPrint(
                'LiveMapWidget: GoogleMap created at ${driverPosition.latitude}, ${driverPosition.longitude}',
              );
              _mapController = controller;
              _mapController?.animateCamera(
                CameraUpdate.newLatLngZoom(
                  LatLng(driverPosition.latitude, driverPosition.longitude),
                  15,
                ),
              );
            },
            myLocationEnabled: true,
            myLocationButtonEnabled: true,
            markers: _markers,
            circles: _circles,
            polylines: _polylines,
            mapType: MapType.normal,
          ),
        ),

        // Control buttons
        Positioned(
          top: 16,
          right: 16,
          child: Column(
            children: [
              // Fullscreen button
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 4)],
                ),
                child: IconButton(
                  onPressed: _openFullscreenMap,
                  icon: const Icon(Icons.fullscreen),
                  tooltip: 'Fullscreen Map',
                ),
              ),
              const SizedBox(height: 8),

              // Center on driver
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 4)],
                ),
                child: IconButton(
                  onPressed: _centerOnUser,
                  icon: const Icon(Icons.my_location),
                  tooltip: 'Center on Driver',
                ),
              ),
              const SizedBox(height: 8),

              // Clear routes
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 4)],
                ),
                child: IconButton(
                  onPressed: () {
                    setState(() {
                      _polylines.clear();
                    });
                  },
                  icon: const Icon(Icons.clear_all),
                  tooltip: 'Clear Routes',
                ),
              ),
            ],
          ),
        ),

        // Info panel at bottom
        Positioned(
          bottom: 16,
          left: 16,
          right: 16,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              boxShadow: [
                const BoxShadow(color: Colors.black26, blurRadius: 4),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _InfoItem(
                  icon: Icons.local_taxi,
                  title: 'Driver',
                  subtitle: 'Your Location',
                  color: AppColors.primaryYellow,
                ),
                if (widget.allPassengers != null) ...[
                  _InfoItem(
                    icon: Icons.person,
                    title: 'Passengers',
                    subtitle:
                        '${widget.allPassengers!.where((p) {
                          double distance = _calculateDistance(driverPosition.latitude, driverPosition.longitude, _coordinateOrFallback(p['latitude'], _demoMumbaiLatitude), _coordinateOrFallback(p['longitude'], _demoMumbaiLongitude));
                          return distance <= 3.0;
                        }).length} nearby',
                    color: Colors.red,
                  ),
                ],
                if (widget.busStops != null) ...[
                  _InfoItem(
                    icon: Icons.directions_bus,
                    title: 'Bus Stops',
                    subtitle:
                        '${widget.busStops!.where((s) {
                          double distance = _calculateDistance(driverPosition.latitude, driverPosition.longitude, _coordinateOrFallback(s['latitude'], _demoMumbaiLatitude), _coordinateOrFallback(s['longitude'], _demoMumbaiLongitude));
                          return distance <= 3.0;
                        }).length} within 3km',
                    color: Colors.blue,
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  // --- PASTED THE MISSING HELPER FUNCTION ---
  /// Helper function to load and resize a map marker icon.
  Future<BitmapDescriptor> getResizedMarkerIcon(
    String imagePath,
    int width,
  ) async {
    // 1. Load the image asset as bytes
    final ByteData byteData = await rootBundle.load(imagePath);
    final Uint8List list = byteData.buffer.asUint8List();

    // 2. Decode the image to get its properties
    final ui.Codec codec = await ui.instantiateImageCodec(
      list,
      targetWidth: width, // THIS IS THE MAGIC
    );

    // 3. Get the resized image frame
    final ui.FrameInfo frameInfo = await codec.getNextFrame();
    final ByteData? resizedByteData = await frameInfo.image.toByteData(
      format: ui.ImageByteFormat.png,
    );

    if (resizedByteData == null) {
      throw Exception("Failed to resize marker icon");
    }

    // 4. Create the BitmapDescriptor
    return BitmapDescriptor.fromBytes(resizedByteData.buffer.asUint8List());
  }
}

class FullscreenMapScreen extends StatefulWidget {
  final String? rideId;
  final DailyRoute? dailyRoute;
  final Map<String, dynamic>? passengerLocation;
  final List<Map<String, dynamic>>? busStops;
  final List<Map<String, dynamic>>? allPassengers;
  final Position? currentDriverPosition;
  final Set<Marker> markers;
  final Set<Circle> circles;
  final Set<Polyline> polylines;

  const FullscreenMapScreen({
    Key? key,
    this.rideId,
    this.dailyRoute,
    this.passengerLocation,
    this.busStops,
    this.allPassengers,
    this.currentDriverPosition,
    required this.markers,
    required this.circles,
    required this.polylines,
  }) : super(key: key);

  @override
  State<FullscreenMapScreen> createState() => _FullscreenMapScreenState();
}

class _FullscreenMapScreenState extends State<FullscreenMapScreen> {
  GoogleMapController? _mapController;
  LatLng? _pickupLocation;
  LatLng? _destinationLocation;
  late Set<Marker> _mapMarkers;
  bool _isLoadingMapData = true;

  @override
  void initState() {
    super.initState();
    _mapMarkers = Set<Marker>.from(widget.markers);
    _initializeMapData();
  }

  double? _toDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '');
  }

  void _showFallbackMap() {
    if (!mounted) return;

    final fallbackLocation = LatLng(_demoMumbaiLatitude, _demoMumbaiLongitude);
    setState(() {
      _pickupLocation = fallbackLocation;
      _destinationLocation = null;
      _mapMarkers = {
        ...widget.markers,
        Marker(
          markerId: const MarkerId('demo_mumbai_location'),
          position: fallbackLocation,
          icon: BitmapDescriptor.defaultMarkerWithHue(
            BitmapDescriptor.hueGreen,
          ),
          infoWindow: InfoWindow(title: 'Demo Location', snippet: 'Mumbai'),
        ),
      };
      _isLoadingMapData = false;
    });

    _mapController?.animateCamera(
      CameraUpdate.newLatLngZoom(fallbackLocation, 14.0),
    );
  }

  void _initializeMapData() async {
    if (widget.rideId == null) {
      _showFallbackMap();
      return;
    }

    try {
      final ride = await Supabase.instance.client
          .from('rides')
          .select()
          .eq('id', widget.rideId!)
          .single()
          .timeout(const Duration(seconds: 3));

      if (!mounted) return;

      final startLat = _toDouble(ride['start_location_lat']);
      final startLng = _toDouble(ride['start_location_lng']);
      final endLat = _toDouble(ride['end_location_lat']);
      final endLng = _toDouble(ride['end_location_lng']);
      final pickupLat = startLat ?? _demoMumbaiLatitude;
      final pickupLng = startLng ?? _demoMumbaiLongitude;

      setState(() {
        _pickupLocation = LatLng(pickupLat, pickupLng);
        if (endLat != null && endLng != null) {
          _destinationLocation = LatLng(endLat, endLng);
        }

        _mapMarkers = {
          ...widget.markers,
          Marker(
            markerId: const MarkerId('ride_pickup'),
            position: _pickupLocation!,
            icon: BitmapDescriptor.defaultMarkerWithHue(
              BitmapDescriptor.hueGreen,
            ),
              infoWindow: InfoWindow(
                title: 'Pickup',
                snippet:
                  ride['origin']?.toString() ?? 'Origin Not Specified',
              ),
            ),
          if (_destinationLocation != null)
            Marker(
              markerId: const MarkerId('ride_destination'),
              position: _destinationLocation!,
              icon: BitmapDescriptor.defaultMarkerWithHue(
                BitmapDescriptor.hueRed,
              ),
              infoWindow: InfoWindow(
                title: 'Destination',
                snippet:
                    ride['destination']?.toString() ??
                    'Destination Not Specified',
              ),
            ),
        };
        _isLoadingMapData = false;
      });

      _mapController?.animateCamera(
        CameraUpdate.newLatLngZoom(_pickupLocation!, 14.0),
      );
    } catch (e) {
      debugPrint('Error loading ride map data: $e');
      _showFallbackMap();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb &&
        defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      return Scaffold(
        appBar: AppBar(title: const Text('Live Map')),
        body: const _UnsupportedMapPlaceholder(),
      );
    }

    if (_isLoadingMapData || _pickupLocation == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: GoogleMap(
              initialCameraPosition: CameraPosition(
                target: _pickupLocation!,
                zoom: 14,
              ),
              onMapCreated: (controller) {
                debugPrint(
                  'FullscreenMapScreen: GoogleMap created at ${_pickupLocation!.latitude}, ${_pickupLocation!.longitude}',
                );
                _mapController = controller;
                if (_pickupLocation != null) {
                  _mapController?.animateCamera(
                    CameraUpdate.newLatLngZoom(_pickupLocation!, 15.0),
                  );
                }
              },
              myLocationEnabled: true,
              myLocationButtonEnabled: true,
              markers: _mapMarkers,
              circles: widget.circles,
              polylines: widget.polylines,
              mapType: MapType.normal,
            ),
          ),

          // Back button
          Positioned(
            top: MediaQuery.of(context).padding.top + 16,
            left: 16,
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 4)],
              ),
              child: IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.arrow_back),
                tooltip: 'Back',
              ),
            ),
          ),

          // Title
          Positioned(
            top: MediaQuery.of(context).padding.top + 16,
            left: 70,
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 4)],
              ),
              child: Text(
                'Live Map',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;

  const _InfoItem({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: color, size: 20),
        Text(
          title,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
        Text(subtitle, style: TextStyle(fontSize: 10, color: Colors.grey[600])),
      ],
    );
  }
}

class _UnsupportedMapPlaceholder extends StatelessWidget {
  final VoidCallback? onRetry;

  const _UnsupportedMapPlaceholder({this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.grey[100],
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.map_outlined, size: 56, color: Colors.grey[700]),
              const SizedBox(height: 16),
              const Text(
                'Live map is not available on Windows in this build.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Text(
                'The app still runs, but this screen needs Android, iOS, or web for Google Maps.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey[700]),
              ),
              if (onRetry != null) ...[
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Refresh location'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
