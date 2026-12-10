import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// Koordinat Kost Akbar Kediri.
const LatLng kKostAkbarLatLng = LatLng(-7.809955114543438, 111.98394569295631);

/// Layar OpenStreetMap Lanjut sesuai Modul 15:
/// - Marker Kost Akbar & Lokasi Saya (GPS)
/// - Chip Refresh lokasi
/// - Pencarian Lokasi Tujuan (Geocoding Nominatim) + Rute OSRM + Jarak & Durasi
/// - Tombol Polyline, Polygon, dan Hapus Overlay
class OsmMapScreen extends StatefulWidget {
  const OsmMapScreen({super.key});

  @override
  State<OsmMapScreen> createState() => _OsmMapScreenState();
}

class _OsmMapScreenState extends State<OsmMapScreen> {
  final MapController _mapController = MapController();
  final TextEditingController _edTujuan = TextEditingController();

  double _lat = kKostAkbarLatLng.latitude;
  double _lng = kKostAkbarLatLng.longitude;
  bool _updateLokasiSekaliSaja = true;

  String _txPosisku = 'Mencari lokasi GPS...';
  String _txTujuan = 'Lokasi tujuan belum dipilih';
  String _txInfo = 'Jarak & durasi rute akan tampil di sini';

  final List<Polyline> _polylines = [];
  final List<Polygon> _polygons = [];
  final List<Marker> _dynamicMarkers = [];

  @override
  void initState() {
    super.initState();
    _ambilLokasiGps();
  }

  @override
  void dispose() {
    _edTujuan.dispose();
    _mapController.dispose();
    super.dispose();
  }

  /// Mendapatkan posisi GPS pengguna (menggantikan AirLocation pada modul).
  Future<void> _ambilLokasiGps() async {
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) {
          setState(() {
            _txPosisku =
                'Izin lokasi ditolak.\nPusat peta di Kost Akbar ($_lat, $_lng)';
          });
        }
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );

      if (!mounted) return;
      setState(() {
        _lat = pos.latitude;
        _lng = pos.longitude;
        _txPosisku = 'Lat = $_lat\nLng = $_lng';
      });
      _mapController.move(LatLng(_lat, _lng), 16.0);
      await _drawRoute(LatLng(_lat, _lng), kKostAkbarLatLng, 'Kost Akbar');
    } catch (e) {
      if (mounted) {
        setState(() {
          _txPosisku = 'GPS tidak aktif.\nDefault: Kost Akbar';
        });
      }
    }
  }

  /// Menggambar banyak garis (Polyline) sesuai fungsi drawPolyline() modul dosen.
  void _drawPolyline() {
    final points = [
      LatLng(_lat, _lng),
      LatLng(_lat, _lng + 0.00200),
      LatLng(_lat + 0.00200, _lng + 0.00200),
      LatLng(_lat + 0.00200, _lng - 0.00200),
      LatLng(_lat - 0.00200, _lng - 0.00200),
      LatLng(_lat - 0.00200, _lng + 0.00200),
      LatLng(_lat - 0.00050, _lng + 0.00200),
    ];

    setState(() {
      _polylines.add(
        Polyline(
          points: points,
          color: Colors.blue,
          strokeWidth: 5,
        ),
      );
    });

    _mapController.fitCamera(
      CameraFit.bounds(
        bounds: LatLngBounds.fromPoints(points),
        padding: const EdgeInsets.all(48),
      ),
    );
  }

  /// Menggambar area dengan banyak sudut (Polygon) di sekitar Kost Akbar.
  void _drawPolygon() {
    final lat = kKostAkbarLatLng.latitude;
    final lng = kKostAkbarLatLng.longitude;
    final points = [
      LatLng(lat + 0.00200, lng + 0.00200),
      LatLng(lat + 0.00200, lng - 0.00200),
      LatLng(lat - 0.00200, lng - 0.00200),
      LatLng(lat - 0.00200, lng + 0.00200),
    ];

    setState(() {
      _polygons.add(
        Polygon(
          points: points,
          color: const Color.fromARGB(128, 0, 255, 0),
          borderColor: const Color.fromARGB(255, 0, 100, 0),
          borderStrokeWidth: 3,
        ),
      );
    });

    _mapController.fitCamera(
      CameraFit.bounds(
        bounds: LatLngBounds.fromPoints(points),
        padding: const EdgeInsets.all(48),
      ),
    );
  }

  /// Mencari lokasi tujuan menggunakan Nominatim Geocoder lalu menggambar rute OSRM.
  Future<void> _cariLokasi(String query) async {
    final q = query.trim();
    if (q.isEmpty) return;

    try {
      final geoUri = Uri.parse(
        'https://nominatim.openstreetmap.org/search?q=${Uri.encodeComponent(q)}&format=json&limit=1',
      );
      final geoRes = await http.get(
        geoUri,
        headers: {'User-Agent': 'KostAkbarMobile/1.0'},
      );

      if (geoRes.statusCode != 200) return;
      final list = jsonDecode(geoRes.body) as List<dynamic>;
      if (list.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Lokasi tujuan tidak ditemukan.')),
          );
        }
        return;
      }

      final item = list.first as Map<String, dynamic>;
      final destLat = double.parse(item['lat'] as String);
      final destLng = double.parse(item['lon'] as String);
      final destPoint = LatLng(destLat, destLng);

      if (mounted) {
        setState(() {
          _txTujuan = 'Lat = $destLat, Lng = $destLng';
        });
      }

      await _drawRoute(kKostAkbarLatLng, destPoint, q);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal mencari lokasi: $e')),
        );
      }
    }
  }

  /// Menggambar rute antar dua lokasi menggunakan OSRM RoadManager.
  Future<void> _drawRoute(
    LatLng startPoint,
    LatLng destPoint,
    String title,
  ) async {
    try {
      final osrmUri = Uri.parse(
        'https://router.project-osrm.org/route/v1/driving/'
        '${startPoint.longitude},${startPoint.latitude};'
        '${destPoint.longitude},${destPoint.latitude}'
        '?overview=full&geometries=geojson',
      );
      final res = await http.get(osrmUri);
      if (res.statusCode != 200) {
        throw Exception('HTTP ${res.statusCode}');
      }

      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final routes = data['routes'] as List<dynamic>?;
      if (routes == null || routes.isEmpty) {
        throw Exception('Rute tidak tersedia');
      }

      final route = routes.first as Map<String, dynamic>;
      final distanceKm = ((route['distance'] as num).toDouble()) / 1000.0;
      final durationSec = (route['duration'] as num).toInt();
      final jam = durationSec ~/ 3600;
      final menit = (durationSec % 3600) ~/ 60;
      final detik = durationSec % 60;

      final coords =
          (route['geometry']['coordinates'] as List<dynamic>)
              .map((c) => LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()))
              .toList();

      if (!mounted) return;
      setState(() {
        _txInfo =
            'Jarak tempuh = ${distanceKm.toStringAsFixed(2)} km, '
            'durasi = $jam jam $menit menit $detik detik';
        _polylines.add(
          Polyline(
            points: coords,
            color: const Color.fromARGB(255, 228, 0, 92),
            strokeWidth: 5,
          ),
        );
        _dynamicMarkers.add(
          Marker(
            point: destPoint,
            width: 120,
            height: 60,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(6),
                    boxShadow: const [BoxShadow(blurRadius: 3, color: Colors.black26)],
                  ),
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
                  ),
                ),
                const Icon(Icons.location_on, color: Colors.pink, size: 28),
              ],
            ),
          ),
        );
      });

      _mapController.fitCamera(
        CameraFit.bounds(
          bounds: LatLngBounds.fromPoints(coords),
          padding: const EdgeInsets.all(48),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gagal mendapatkan rute perjalanan.')),
        );
      }
    }
  }

  /// Menghapus seluruh overlay dinamis (fabDelete).
  void _clearOverlays() {
    setState(() {
      _polylines.clear();
      _polygons.clear();
      _dynamicMarkers.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Peta Lokasi Kost Akbar (OSM)'),
      ),
      body: Column(
        children: [
          // Panel kontrol atas sesuai activity_main.xml modul dosen
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
            child: Column(
              children: [
                Row(
                  children: [
                    FilterChip(
                      label: const Text('Refresh'),
                      selected: _updateLokasiSekaliSaja,
                      onSelected: (val) {
                        setState(() => _updateLokasiSekaliSaja = val);
                        _ambilLokasiGps();
                      },
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        color: const Color(0xFFFFF9C4),
                        child: Text(
                          _txPosisku,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _edTujuan,
                        decoration: const InputDecoration(
                          hintText: 'Lokasi Tujuan',
                          isDense: true,
                          contentPadding:
                              EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: () => _cariLokasi(_edTujuan.text),
                      child: const Text('Cari'),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  color: const Color(0xFFB2EBF2),
                  child: Text(_txTujuan, style: const TextStyle(fontSize: 12)),
                ),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  color: const Color(0xFFDCEDC8),
                  child: Text(_txInfo, style: const TextStyle(fontSize: 12)),
                ),
              ],
            ),
          ),

          // Peta OpenStreetMap
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Stack(
                children: [
                  FlutterMap(
                    mapController: _mapController,
                    options: const MapOptions(
                      initialCenter: kKostAkbarLatLng,
                      initialZoom: 16.0,
                    ),
                    children: [
                      TileLayer(
                        urlTemplate:
                            'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'com.kostakbar.mobile',
                      ),
                      PolygonLayer(polygons: _polygons),
                      PolylineLayer(polylines: _polylines),
                      MarkerLayer(
                        markers: [
                          // Marker Kost Akbar
                          Marker(
                            point: kKostAkbarLatLng,
                            width: 120,
                            height: 64,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(6),
                                    boxShadow: const [
                                      BoxShadow(blurRadius: 3, color: Colors.black26),
                                    ],
                                  ),
                                  child: const Text(
                                    'Kost Akbar',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                const Icon(
                                  Icons.home_work_rounded,
                                  color: Colors.red,
                                  size: 30,
                                ),
                              ],
                            ),
                          ),
                          // Marker Lokasi Saya
                          Marker(
                            point: LatLng(_lat, _lng),
                            width: 40,
                            height: 40,
                            child: const Icon(
                              Icons.my_location_rounded,
                              color: Colors.blue,
                              size: 26,
                            ),
                          ),
                          ..._dynamicMarkers,
                        ],
                      ),
                    ],
                  ),

                  // FAB Polyline, Polygon, Delete sesuai layout modul dosen
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Column(
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            FloatingActionButton.small(
                              heroTag: 'fabPolygon',
                              backgroundColor: const Color(0xFFBBDEFB),
                              onPressed: _drawPolygon,
                              tooltip: 'Draw Polygon',
                              child: const Icon(Icons.pentagon_outlined,
                                  color: Colors.black87),
                            ),
                            const SizedBox(width: 8),
                            FloatingActionButton.small(
                              heroTag: 'fabPolyline',
                              backgroundColor: const Color(0xFFBBDEFB),
                              onPressed: _drawPolyline,
                              tooltip: 'Draw Polyline',
                              child: const Icon(Icons.timeline_rounded,
                                  color: Colors.black87),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        FloatingActionButton.small(
                          heroTag: 'fabDelete',
                          backgroundColor: const Color(0xFFF8BBD0),
                          onPressed: _clearOverlays,
                          tooltip: 'Hapus Overlay',
                          child: const Icon(Icons.delete_outline_rounded,
                              color: Colors.black87),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

