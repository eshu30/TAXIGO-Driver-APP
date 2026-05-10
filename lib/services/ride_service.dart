import 'package:supabase_flutter/supabase_flutter.dart';

class RideService {
  final SupabaseClient _supabase = Supabase.instance.client;

  Future<bool> acceptRide(String rideId) async {
    final driverId = _supabase.auth.currentUser!.id;

    try {
      final data = await _supabase
          .from('rides')
          .update({
            'driver_id': driverId,
            'status': 'active',
          })
          .eq('id', rideId)
          .isFilter('driver_id', null)
          .select();

      return data.isNotEmpty;
    } catch (e) {
      print("Error accepting ride: $e");
      return false;
    }
  }

  Stream<List<Map<String, dynamic>>> watchAvailableRides() {
    return _supabase
        .from('rides')
        .stream(primaryKey: ['id'])
        .eq('status', 'searching')
        .order('created_at', ascending: false)
        .map((rides) => rides.where((ride) => ride['driver_id'] == null).toList());
  }

  Future<void> updateRideLocation(
    String rideId, {
    required double latitude,
    required double longitude,
  }) async {
    await _supabase
        .from('rides')
        .update({
          'start_location_lat': latitude,
          'start_location_lng': longitude,
        })
        .eq('id', rideId);
  }

  Future<void> completeRide(String rideId) async {
    await _supabase
        .from('rides')
        .update({'status': 'completed'})
        .eq('id', rideId);
  }
}
