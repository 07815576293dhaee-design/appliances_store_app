import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geolocator/geolocator.dart';

class MapPickerScreen extends StatefulWidget {
  const MapPickerScreen({super.key});

  @override
  State<MapPickerScreen> createState() => _MapPickerScreenState();
}

class _MapPickerScreenState extends State<MapPickerScreen> {
  GoogleMapController? _mapController;
  
  // موقع افتراضي (مركز المحافظة مثلاً) يظهر بشكل مؤقت
  LatLng _currentPosition = const LatLng(32.024, 44.346); 
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _getUserCurrentLocation();
  }

  // دالة جلب الموقع الحالي 
  Future<void> _getUserCurrentLocation() async {
    bool serviceEnabled;
    LocationPermission permission;

    serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      setState(() => _isLoading = false);
      return;
    }

    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        setState(() => _isLoading = false);
        return;
      }
    }
    
    if (permission == LocationPermission.deniedForever) {
      setState(() => _isLoading = false);
      return;
    } 

    // جلب إحداثيات الموقع الحالي
    Position position = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high);
    
    if (mounted) {
      setState(() {
        _currentPosition = LatLng(position.latitude, position.longitude);
        _isLoading = false;
      });

      // توجيه الخريطة للموقع الحالي فوراً
      _mapController?.animateCamera(
        CameraUpdate.newLatLngZoom(_currentPosition, 16.5),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0083B0),
        title: const Text("تحديد موقع المكتب بدقة", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: _isLoading 
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF0083B0)))
          : Stack(
              children: [
                GoogleMap(
                  padding: const EdgeInsets.only(bottom: 110, top: 20), // padding إضافي لتظهر أزرار جوجل بشكل جيد
                  initialCameraPosition: CameraPosition(
                    target: _currentPosition,
                    zoom: 16.5,
                  ),
                  myLocationEnabled: true, // 🌟 تفعيل النقطة الزرقاء لمكانك
                  myLocationButtonEnabled: true, // 🌟 تفعيل زر العودة لمكانك
                  onMapCreated: (controller) {
                    _mapController = controller;
                    _mapController?.animateCamera(CameraUpdate.newLatLngZoom(_currentPosition, 16.5));
                  },
                  // 🌟 هنا السر: عند سحب الخريطة، يتم تحديث الإحداثيات بصمت لتطابق مركز الخريطة 🌟
                  onCameraMove: (CameraPosition position) {
                    _currentPosition = position.target;
                  },
                ),
                
                // 🌟 المؤشر (السهم) الثابت في منتصف الشاشة دائماً 🌟
                // لا يتحرك مع الخريطة، بل الخريطة تتحرك تحته
                const Center(
                  child: Padding(
                    padding: EdgeInsets.only(bottom: 35.0), // لرفع الأيقونة قليلاً ليكون رأس الدبوس في المركز تماماً
                    child: Icon(Icons.location_pin, size: 50, color: Colors.red),
                  ),
                ),
                
                // زر التأكيد السفلي
                Positioned(
                  bottom: 45,
                  left: 20,
                  right: 20,
                  child: SizedBox(
                    height: 50,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0083B0),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      icon: const Icon(Icons.check_circle, color: Colors.white),
                      label: const Text("تأكيد هذا الموقع واختياره", style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                      onPressed: () {
                        // إرجاع الإحداثيات المحددة (التي يشير إليها السهم في المركز)
                        Navigator.pop(context, _currentPosition);
                      },
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}