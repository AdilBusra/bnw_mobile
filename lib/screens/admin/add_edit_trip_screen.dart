import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/admin/admin_models.dart';
import '../../core/admin/admin_store.dart';
import '../../widgets/admin/admin_ui.dart';
import '../../widgets/common/trip_facilities.dart';

class AddEditTripScreen extends StatefulWidget {
  final String? tripId;
  const AddEditTripScreen({super.key, this.tripId});
  @override
  State<AddEditTripScreen> createState() => _AddEditTripScreenState();
}

class _AddEditTripScreenState extends State<AddEditTripScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name,
      _destination,
      _description,
      _price,
      _capacity;
  DateTime? _start, _end;
  String _category = 'Group', _imageAsset = 'assets/images/nature.jfif';
  String? _photo, _dateError, _facilityError, _photoError;
  final Set<String> _facilities = {};
  bool _saving = false, _pickingImage = false, _missing = false;

  static const _presetAssets = [
    {'label': 'Default Nature', 'path': 'assets/images/nature.jfif'},
    {'label': 'Bukit Holbung', 'path': 'assets/images/holbung.png'},
    {'label': 'Pantai Parbaba', 'path': 'assets/images/parbaba.png'},
    {'label': 'Sipolha 1', 'path': 'assets/images/sipolha1.png'},
    {'label': 'Sipolha 2', 'path': 'assets/images/sipolha2.png'},
  ];

  bool get _editing => widget.tripId != null;
  int get _duration => _start == null || _end == null
      ? 0
      : calendarDay(_end!).difference(calendarDay(_start!)).inDays + 1;

  @override
  void initState() {
    super.initState();
    final trip = widget.tripId == null
        ? null
        : AdminStore.instance.tripById(widget.tripId!);
    _missing = _editing && trip == null;
    _name = TextEditingController(text: trip?.name ?? '');
    _destination = TextEditingController(text: trip?.destination ?? '');
    _description = TextEditingController(text: trip?.description ?? '');
    _price = TextEditingController(text: trip?.price.toString() ?? '');
    _capacity = TextEditingController(text: trip?.capacity.toString() ?? '');
    if (trip != null) {
      _start = trip.startDate;
      _end = trip.endDate;
      _category = trip.category;
      _photo = trip.imageBase64;
      _imageAsset = trip.imageAsset;
      _facilities.addAll(trip.facilities);
    }
  }

  @override
  void dispose() {
    for (final controller in [
      _name,
      _destination,
      _description,
      _price,
      _capacity,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _pickFromGallery() async {
    setState(() => _pickingImage = true);
    try {
      final image = await pickPhoto();
      if (mounted && image != null) {
        setState(() {
          _photo = image;
          _photoError = null;
        });
      }
    } catch (error) {
      if (mounted) {
        notice(
          context,
          error is ArgumentError
              ? friendlyError(error)
              : 'Gagal membuka galeri. Periksa izin foto aplikasi atau pilih dari galeri bawaan.',
        );
      }
    } finally {
      if (mounted) setState(() => _pickingImage = false);
    }
  }

  void _showCoverPickerSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Pilih Cover Trip',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Color(0xFF134B4F),
              ),
            ),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const CircleAvatar(
                backgroundColor: Color(0xFFFFE5EE),
                child: Icon(
                  Icons.photo_library_rounded,
                  color: Color(0xFFF33A76),
                ),
              ),
              title: const Text(
                'Unggah dari Galeri Perangkat',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: const Text('Pilih foto baru dari penyimpanan HP'),
              onTap: () {
                Navigator.pop(ctx);
                _pickFromGallery();
              },
            ),
            const Divider(height: 24),
            const Text(
              'Atau pilih dari aset destinasi:',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Colors.black54,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 105,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _presetAssets.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (context, index) {
                  final item = _presetAssets[index];
                  final path = item['path']!;
                  final isSelected = _photo == null && _imageAsset == path;
                  return GestureDetector(
                    onTap: () {
                      setState(() {
                        _photo = null;
                        _imageAsset = path;
                        _photoError = null;
                      });
                      Navigator.pop(ctx);
                    },
                    child: Column(
                      children: [
                        Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isSelected
                                  ? const Color(0xFFF33A76)
                                  : Colors.transparent,
                              width: 2.5,
                            ),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.asset(
                              path,
                              width: 80,
                              height: 76,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item['label']!,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: isSelected
                                ? FontWeight.bold
                                : FontWeight.normal,
                            color: isSelected
                                ? const Color(0xFFF33A76)
                                : Colors.black87,
                          ),
                        ),
                      ],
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

  Future<void> _pickDate(bool start) async {
    final today = calendarDay(AdminStore.instance.clock());
    var first = _editing ? DateTime(2000) : today;
    if (!start && _start != null) first = _start!;
    var initial = (start ? _start : _end) ?? _start ?? today;
    if (initial.isBefore(first)) initial = first;
    var last = DateTime(today.year + 20, 12, 31);
    if (initial.isAfter(last)) last = initial;
    final result = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
    );
    if (!mounted || result == null) return;
    setState(() {
      if (start) {
        _start = result;
        if (_end != null && _end!.isBefore(result)) _end = null;
      } else {
        _end = result;
      }
      _dateError = null;
    });
  }

  Future<void> _save() async {
    final valid = _formKey.currentState!.validate();
    setState(() {
      _dateError = _start == null || _end == null || _duration < 1
          ? 'Pilih tanggal keberangkatan dan selesai yang valid.'
          : null;
      _facilityError =
      _facilities.isEmpty ? 'Pilih minimal satu fasilitas.' : null;
      _photoError = (_photo == null && _imageAsset.isEmpty)
          ? 'Cover trip wajib dipilih.'
          : null;
    });
    if (!valid ||
        _dateError != null ||
        _facilityError != null ||
        _photoError != null) {
      notice(
        context,
        'Harap lengkapi semua field yang bertanda merah sebelum menyimpan.',
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final trip = AdminTrip(
        id: widget.tripId ?? AdminStore.instance.newTripId(),
        name: _name.text.trim(),
        destination: _destination.text.trim(),
        description: _description.text.trim(),
        category: _category,
        startDate: _start!,
        endDate: _end!,
        price: int.parse(_price.text),
        capacity: int.parse(_capacity.text),
        facilities: tripFacilities
            .where((f) => _facilities.contains(f.label))
            .map((f) => f.label)
            .toList(),
        imageBase64: _photo,
        imageAsset: _imageAsset,
      );
      await AdminStore.instance.saveTrip(trip, editing: _editing);
      if (!mounted) return;
      notice(
        context,
        _editing
            ? 'Perubahan trip berhasil disimpan.'
            : 'Trip baru berhasil ditambahkan.',
      );
      Navigator.pop(context, trip.id);
    } catch (error) {
      if (mounted) notice(context, friendlyError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _fieldLabel(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 6, left: 2),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.w700,
        color: Color(0xFF134B4F),
      ),
    ),
  );

  Widget _field(
      String label,
      TextEditingController controller, {
        String? hint,
        int lines = 1,
        bool number = false,
        double bottomSpace = 14,
      }) =>
      Padding(
        padding: EdgeInsets.only(bottom: bottomSpace),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _fieldLabel(label),
            TextFormField(
              controller: controller,
              enabled: !_saving,
              maxLines: lines,
              style: const TextStyle(fontSize: 14),
              keyboardType: number
                  ? TextInputType.number
                  : lines > 1
                  ? TextInputType.multiline
                  : TextInputType.text,
              inputFormatters:
              number ? [FilteringTextInputFormatter.digitsOnly] : null,
              decoration: InputDecoration(
                hintText: hint ?? 'Masukkan $label',
                hintStyle: const TextStyle(fontSize: 13),
                floatingLabelBehavior: FloatingLabelBehavior.never,
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(
                    color: Color(0xFF134B4F),
                    width: 1.5,
                  ),
                ),
              ),
              validator: (v) {
                if (v == null || v.trim().isEmpty) return '$label wajib diisi';
                if (number) {
                  final value = int.tryParse(v);
                  if (value == null || value <= 0 || value > 1000000000000) {
                    return 'Angka tidak valid';
                  }
                  if (controller == _capacity &&
                      _editing &&
                      value <
                          AdminStore.instance.reservedSeats(widget.tripId!)) {
                    return 'Min ${AdminStore.instance.reservedSeats(widget.tripId!)} kursi';
                  }
                }
                return null;
              },
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) => AdminPage(
    title: _editing ? 'Edit Trip' : 'Add New Trip',
    showProfileAction: false,
    body: _missing
        ? const EmptyState(
      title: 'Trip tidak ditemukan',
      message: 'Kembali ke daftar trip.',
    )
        : SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
        child: Form(
          key: _formKey,
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              physics: const NeverScrollableScrollPhysics(),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        InkWell(
                          onTap: _saving || _pickingImage
                              ? null
                              : _showCoverPickerSheet,
                          borderRadius: BorderRadius.circular(18),
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Row(
                              children: [
                                ClipRRect(
                                  borderRadius:
                                  BorderRadius.circular(14),
                                  child: Image(
                                    image: _photo == null
                                        ? AssetImage(_imageAsset)
                                        : MemoryImage(
                                      base64Decode(_photo!),
                                    ) as ImageProvider,
                                    height: 76,
                                    width: 96,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) =>
                                    const SizedBox(
                                      height: 76,
                                      width: 96,
                                      child: Icon(
                                        Icons.photo_outlined,
                                        size: 32,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _pickingImage
                                            ? 'Membuka galeri...'
                                            : 'Cover Destinasi Trip',
                                        style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFF134B4F),
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      const Text(
                                        'Ketuk untuk mengganti foto',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: Colors.black54,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const Icon(
                                  Icons.camera_alt_outlined,
                                  color: Color(0xFFF33A76),
                                  size: 24,
                                ),
                                const SizedBox(width: 4),
                              ],
                            ),
                          ),
                        ),
                        if (_photoError != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              _photoError!,
                              style: const TextStyle(
                                color: Colors.red,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: _field(
                                'Trip Name',
                                _name,
                                hint: 'Nama paket trip',
                                bottomSpace: 14,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _field(
                                'Destination',
                                _destination,
                                hint: 'Lokasi tujuan',
                                bottomSpace: 14,
                              ),
                            ),
                          ],
                        ),
                        _field(
                          'Description',
                          _description,
                          hint: 'Deskripsi singkat perjalanan...',
                          lines: 3,
                          bottomSpace: 14,
                        ),
                        _fieldLabel('Kategori'),
                        DropdownButtonFormField<String>(
                          initialValue: _category,
                          style: const TextStyle(
                            fontSize: 14,
                            color: Colors.black87,
                          ),
                          decoration: InputDecoration(
                            floatingLabelBehavior:
                            FloatingLabelBehavior.never,
                            filled: true,
                            fillColor: Colors.white,
                            contentPadding:
                            const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide.none,
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide.none,
                            ),
                          ),
                          items: ['Group', 'Private']
                              .map(
                                (v) => DropdownMenuItem(
                              value: v,
                              child: Text(v),
                            ),
                          )
                              .toList(),
                          onChanged: _saving
                              ? null
                              : (v) {
                            if (v != null) {
                              setState(() => _category = v);
                            }
                          },
                        ),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: tripFacilities
                              .map(
                                (f) => FilterChip(
                              label: Text(
                                f.label,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                ),
                              ),
                              avatar: Icon(
                                f.icon,
                                size: 17,
                                color: f.color,
                              ),
                              selected:
                              _facilities.contains(f.label),
                              onSelected: _saving
                                  ? null
                                  : (selected) => setState(() {
                                if (selected) {
                                  _facilities
                                      .add(f.label);
                                } else {
                                  _facilities
                                      .remove(f.label);
                                }
                                _facilityError = null;
                              }),
                            ),
                          )
                              .toList(),
                        ),
                        if (_facilityError != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              _facilityError!,
                              style: const TextStyle(
                                color: Colors.red,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: InkWell(
                                onTap: _saving
                                    ? null
                                    : () => _pickDate(true),
                                borderRadius:
                                BorderRadius.circular(16),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 14,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius:
                                    BorderRadius.circular(16),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.flight_takeoff_rounded,
                                        size: 20,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                          CrossAxisAlignment
                                              .start,
                                          children: [
                                            const Text(
                                              'Start Date',
                                              style: TextStyle(
                                                fontSize: 13,
                                                fontWeight:
                                                FontWeight.bold,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              _start == null
                                                  ? 'Pilih tgl'
                                                  : dateLabel(
                                                _start!,
                                              ),
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color: Colors.black54,
                                              ),
                                              overflow: TextOverflow
                                                  .ellipsis,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: InkWell(
                                onTap: _saving
                                    ? null
                                    : () => _pickDate(false),
                                borderRadius:
                                BorderRadius.circular(16),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 14,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius:
                                    BorderRadius.circular(16),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.event_available,
                                        size: 20,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                          CrossAxisAlignment
                                              .start,
                                          children: [
                                            const Text(
                                              'End Date',
                                              style: TextStyle(
                                                fontSize: 13,
                                                fontWeight:
                                                FontWeight.bold,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              _end == null
                                                  ? 'Pilih tgl'
                                                  : dateLabel(_end!),
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color: Colors.black54,
                                              ),
                                              overflow: TextOverflow
                                                  .ellipsis,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        Padding(
                          padding: const EdgeInsets.only(
                            top: 6,
                            bottom: 12,
                          ),
                          child: Text(
                            'Total Duration: $_duration hari',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        if (_dateError != null)
                          Text(
                            _dateError!,
                            style: const TextStyle(
                              color: Colors.red,
                              fontSize: 12,
                            ),
                          ),
                        Row(
                          children: [
                            Expanded(
                              child: _field(
                                'Price (Rp)',
                                _price,
                                hint: '1500000',
                                number: true,
                                bottomSpace: 10,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _field(
                                'Total Quota',
                                _capacity,
                                hint: '20',
                                number: true,
                                bottomSpace: 10,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    Column(
                      children: [
                        if (_saving) const LinearProgressIndicator(),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 15,
                                  ),
                                ),
                                onPressed: _saving
                                    ? null
                                    : () => Navigator.pop(context),
                                child: const Text(
                                  'Cancel',
                                  style: TextStyle(fontSize: 15),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: FilledButton(
                                style: FilledButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 15,
                                  ),
                                ),
                                onPressed: _saving || _pickingImage
                                    ? null
                                    : _save,
                                child: Text(
                                  _saving
                                      ? 'Menyimpan...'
                                      : _editing
                                      ? 'Save Changes'
                                      : 'Publish Trip',
                                  style:
                                  const TextStyle(fontSize: 15),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}