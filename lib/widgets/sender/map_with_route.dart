import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

class MapWithRoute extends StatelessWidget {
  final GoogleMapController? mapController;
  final Set<Polyline> polylines;
  final LatLng? pickupLocation;
  final LatLng? dropoffLocation;
  final bool locationPermissionGranted;
  final void Function(LatLng)? onTap;

  const MapWithRoute({
    super.key,
    this.mapController,
    required this.polylines,
    this.pickupLocation,
    this.dropoffLocation,
    this.locationPermissionGranted = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 250,
      child: GoogleMap(
        initialCameraPosition: const CameraPosition(target: LatLng(36.7783, -119.4179), zoom: 10),
        onMapCreated: (controller) {
        },
        myLocationEnabled: locationPermissionGranted,
        myLocationButtonEnabled: false,
        compassEnabled: true,
        onTap: onTap,
        polylines: polylines,
        markers: {
          if (pickupLocation != null)
            Marker(
              markerId: const MarkerId('pickup'),
              position: pickupLocation!,
              icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
            ),
          if (dropoffLocation != null)
            Marker(
              markerId: const MarkerId('dropoff'),
              position: dropoffLocation!,
              icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
            ),
        },
      ),
    );
  }
}