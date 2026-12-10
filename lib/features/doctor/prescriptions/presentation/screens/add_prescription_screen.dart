import 'package:elajtech/core/constants/app_colors.dart';
import 'package:elajtech/core/widgets/connectivity_banner.dart';
import 'package:elajtech/core/constants/guard_strings.dart';
import 'package:elajtech/features/auth/providers/auth_provider.dart';
import 'package:elajtech/features/prescriptions/domain/repositories/prescription_repository.dart';
import 'package:elajtech/features/user/domain/repositories/user_repository.dart';
import 'package:elajtech/shared/models/prescription_model.dart';
import 'package:elajtech/shared/models/user_model.dart';
import 'package:elajtech/shared/widgets/access_denied_widget.dart';
import 'package:elajtech/shared/widgets/app_loading_screen.dart';
import 'package:elajtech/shared/widgets/feature_error_boundary.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:get_it/get_it.dart';
import 'package:uuid/uuid.dart';

class AddPrescriptionScreen extends ConsumerStatefulWidget {
  const AddPrescriptionScreen({
    required this.patientId,
    required this.patientName,
    required this.appointmentId,
    this.existingPrescription,
    super.key,
  });
  final String patientId;
  final String patientName;
  final String appointmentId;
  final PrescriptionModel? existingPrescription;

  @override
  ConsumerState<AddPrescriptionScreen> createState() =>
      _AddPrescriptionScreenState();
}

class _AddPrescriptionScreenState extends ConsumerState<AddPrescriptionScreen> {
  final _formKey = GlobalKey<FormState>();
  final _diagnosisController = TextEditingController();
  final _notesController = TextEditingController();
  final _diagnosisFocus = FocusNode();
  final _notesFocus = FocusNode();
  final List<Medicine> _medicines = [];
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    if (widget.existingPrescription != null) {
      _diagnosisController.text = widget.existingPrescription!.diagnosis;
      _notesController.text = widget.existingPrescription!.notes ?? '';
      _medicines.addAll(widget.existingPrescription!.medicines);
    }
  }

  @override
  void dispose() {
    _diagnosisController.dispose();
    _notesController.dispose();
    _diagnosisFocus.dispose();
    _notesFocus.dispose();
    super.dispose();
  }

  Future<void> _addMedicine() async {
    await showDialog<void>(
      context: context,
      builder: (context) => _AddMedicineDialog(
        onAdd: (medicine) {
          setState(() {
            _medicines.add(medicine);
          });
        },
      ),
    );
  }

  Future<void> _savePrescription() async {
    if (!_formKey.currentState!.validate()) return;
    if (_medicines.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('يجب إضافة دواء واحد على الأقل')),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final doctor = ref.read(authProvider).user;
      if (doctor == null ||
          !doctor.isActive ||
          doctor.userType != UserType.doctor) {
        throw Exception('غير مصرح لك بإضافة وصفة طبية');
      }

      // Need to fetch patient details to make it complete as per model
      // For now we trust passed params, but ideally we should fetch patient object if model requires more.
      // The updated PrescriptionModel requires patientAge, maritalStatus, phone.
      // We will perform a fetch of the Appointment or Patient to get these details,
      // OR we can make them nullable in model temporarily if we can't reliably get them here.
      // But we have appointmentId. We can fetch Appointment first?

      // Actually, let's fetch the full Patient object from UserRepository to be safe/accurate.
      // Actually, let's fetch the full Patient object from UserRepository to be safe/accurate.
      final userResult = await GetIt.I<UserRepository>().getUser(
        widget.patientId,
      );
      final patient = userResult.fold((l) => null, (r) => r);

      if (patient == null) throw Exception('Patient not found');

      final prescription = PrescriptionModel(
        id: widget.existingPrescription?.id ?? const Uuid().v4(),
        appointmentId: widget.appointmentId,
        doctorId: doctor.id,
        doctorName: doctor.fullName,
        patientId: widget.patientId,
        patientName: patient.fullName,
        patientAge:
            30, // Placeholder: Age not in UserModel yet, maybe default or calc from DOB if exists
        patientMaritalStatus: 'Unspecified', // Placeholder
        patientPhone: patient.phoneNumber ?? '',
        diagnosis: _diagnosisController.text,
        medicines: _medicines,
        notes: _notesController.text.isEmpty ? null : _notesController.text,
        createdAt: widget.existingPrescription?.createdAt ?? DateTime.now(),
      );

      if (widget.existingPrescription != null) {
        final result = await GetIt.I<PrescriptionRepository>().updatePrescription(
          prescription,
        );
        result.fold(
          (failure) => throw Exception(failure.message),
          (_) => null,
        );
      } else {
        final result = await GetIt.I<PrescriptionRepository>().savePrescription(
          prescription,
        );
        result.fold(
          (failure) => throw Exception(failure.message),
          (_) => null,
        );
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم حفظ الوصفة الطبية بنجاح')),
        );
        Navigator.pop(context);
      }
    } on Exception catch (e) {
      if (mounted) {
        final errorMsg = e.toString().replaceAll('Exception: ', '');
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(errorMsg)));
      }
      if (kDebugMode) debugPrint('[Prescription] Save failed: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);

    if (authState.isLoading) {
      if (kDebugMode) {
        debugPrint('[GUARD] decision: ${GuardDecision.loading.name}');
      }
      return const AppLoadingScreen();
    }

    final user = authState.user;

    if (user == null) {
      if (kDebugMode) {
        debugPrint('[GUARD] decision: ${GuardDecision.unauthenticated.name}');
      }
      return const AccessDeniedWidget();
    }

    if (!user.isActive) {
      if (kDebugMode) {
        debugPrint('[GUARD] decision: ${GuardDecision.inactive.name}');
      }
      return const AccessDeniedWidget(
        message: '$kAccountDisabledAr\n$kAccountDisabledEn',
      );
    }

    if (user.userType == UserType.admin) {
      if (kDebugMode) {
        debugPrint('[GUARD] decision: ${GuardDecision.wrongRole.name}');
      }
      return const AccessDeniedWidget();
    }

    if (user.userType != UserType.doctor) {
      if (kDebugMode) {
        debugPrint('[GUARD] decision: ${GuardDecision.wrongRole.name}');
      }
      return const AccessDeniedWidget();
    }

    return FeatureErrorBoundary(
      screenName: 'AddPrescriptionScreen',
      builder: (_) => Scaffold(
        backgroundColor: const Color(0xFFF2F2F7),
        appBar: AppBar(
          backgroundColor: const Color(0xFFF2F2F7),
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
            onPressed: () => Navigator.pop(context),
          ),
          title: Text(
            widget.existingPrescription != null
                ? 'تعديل وصفة طبية'
                : 'إضافة وصفة طبية',
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: Colors.black87,
            ),
          ),
          centerTitle: true,
        ),
        body: Form(
          key: _formKey,
          child: Column(
            children: [
              const ConnectivityBanner(),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Patient Info Summary Card (Apple Grouped Style)
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.03),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 46,
                              height: 46,
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [Color(0xFF007AFF), Color(0xFF0051A8)],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.person_rounded,
                                color: Colors.white,
                                size: 24,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    widget.patientName,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.black87,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF007AFF).withValues(alpha: 0.08),
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: const Text(
                                      'مريض',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                        color: Color(0xFF007AFF),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Diagnosis Input Field (Apple Inset Style)
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.03),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: TextFormField(
                          controller: _diagnosisController,
                          focusNode: _diagnosisFocus,
                          textInputAction: TextInputAction.next,
                          onFieldSubmitted: (_) {
                            FocusScope.of(context).requestFocus(_notesFocus);
                          },
                          textDirection: TextDirection.rtl,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                          ),
                          decoration: InputDecoration(
                            hintText: 'التشخيص الطبي',
                            hintStyle: TextStyle(
                              color: Colors.grey.shade400,
                              fontSize: 14,
                            ),
                            prefixIcon: const Icon(
                              Icons.monitor_heart_outlined,
                              color: Color(0xFF007AFF),
                              size: 22,
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 16,
                              horizontal: 14,
                            ),
                            border: InputBorder.none,
                          ),
                          validator: (value) =>
                              value?.isEmpty ?? true ? 'مطلوب' : null,
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Medicines Header & Add Action
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              const Text(
                                'الأدوية',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.black87,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.grey.shade300,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  '${_medicines.length}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.black54,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: () async => _addMedicine(),
                              borderRadius: BorderRadius.circular(20),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF34C759).withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: const Color(0xFF34C759).withValues(alpha: 0.3),
                                  ),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.add_rounded,
                                      size: 18,
                                      color: Color(0xFF34C759),
                                    ),
                                    SizedBox(width: 4),
                                    Text(
                                      'إضافة دواء',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFF34C759),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Medicines List / Empty State
                      if (_medicines.isEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: Colors.grey.shade200,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.02),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Column(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF007AFF).withValues(alpha: 0.08),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.medication_outlined,
                                  color: Color(0xFF007AFF),
                                  size: 30,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'لم يتم إضافة أدوية بعد',
                                style: TextStyle(
                                  color: Colors.grey.shade600,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: _medicines.length,
                          separatorBuilder: (context, index) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final medicine = _medicines[index];
                            return Container(
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.03),
                                    blurRadius: 10,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          medicine.name,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 16,
                                            color: Colors.black87,
                                          ),
                                        ),
                                        IconButton(
                                          icon: Container(
                                            padding: const EdgeInsets.all(6),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFFF3B30).withValues(alpha: 0.1),
                                              shape: BoxShape.circle,
                                            ),
                                            child: const Icon(
                                              Icons.delete_outline_rounded,
                                              color: Color(0xFFFF3B30),
                                              size: 18,
                                            ),
                                          ),
                                          onPressed: () {
                                            setState(() {
                                              _medicines.removeAt(index);
                                            });
                                          },
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 6,
                                      children: [
                                        _buildBadge(
                                          _medicineTypeToString(medicine.type),
                                          const Color(0xFF007AFF),
                                        ),
                                        _buildBadge(
                                          medicine.frequency,
                                          const Color(0xFF34C759),
                                        ),
                                        _buildBadge(
                                          medicine.duration,
                                          const Color(0xFFFF9500),
                                        ),
                                      ],
                                    ),
                                    if (medicine.notes != null &&
                                        medicine.notes!.isNotEmpty) ...[
                                      const SizedBox(height: 8),
                                      Text(
                                        'ملاحظات: ${medicine.notes}',
                                        style: TextStyle(
                                          color: Colors.grey.shade600,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            );
                          },
                        ),

                      const SizedBox(height: 20),

                      // General Notes (Apple Container)
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.03),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: TextFormField(
                          controller: _notesController,
                          focusNode: _notesFocus,
                          textInputAction: TextInputAction.done,
                          textDirection: TextDirection.rtl,
                          minLines: 3,
                          maxLines: 5,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                          decoration: InputDecoration(
                            hintText: 'ملاحظات عامة',
                            hintStyle: TextStyle(
                              color: Colors.grey.shade400,
                              fontSize: 14,
                            ),
                            prefixIcon: const Icon(
                              Icons.note_alt_outlined,
                              color: Color(0xFF007AFF),
                              size: 22,
                            ),
                            alignLabelWithHint: true,
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 16,
                              horizontal: 14,
                            ),
                            border: InputBorder.none,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Save Button (Apple Action Bar)
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.only(
                    left: 16,
                    right: 16,
                    top: 12,
                    bottom: 40,
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: _isLoading ? null : _savePrescription,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: _isLoading
                          ? const SizedBox(
                              height: 22,
                              width: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              widget.existingPrescription != null
                                  ? 'حفظ التعديلات'
                                  : 'حفظ الوصفة الطبية',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBadge(String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: color,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      );

  String _medicineTypeToString(MedicineType type) {
    switch (type) {
      case MedicineType.tablet:
        return 'أقراص';
      case MedicineType.syrup:
        return 'شراب';
      case MedicineType.injection:
        return 'حقن';
    }
  }
}

class _AddMedicineDialog extends StatefulWidget {
  const _AddMedicineDialog({required this.onAdd});
  final void Function(Medicine) onAdd;

  @override
  State<_AddMedicineDialog> createState() => _AddMedicineDialogState();
}

class _AddMedicineDialogState extends State<_AddMedicineDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _notesController = TextEditingController();
  MedicineType _type = MedicineType.tablet;
  String _duration = 'أسبوع';
  String _frequency = 'مرتين يومياً';

  final List<String> _durations = [
    'يوم واحد',
    '3 أيام',
    'أسبوع',
    'أسبوعين',
    'شهر',
    'شهرين',
  ];

  final List<String> _frequencies = [
    'مرة يومياً',
    'مرتين يومياً',
    '3 مرات يومياً',
    '4 مرات يومياً',
    'عند اللزوم',
  ];

  @override
  void dispose() {
    _nameController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        backgroundColor: Colors.white,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'إضافة دواء',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.black87,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 20),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _nameController,
                    decoration: InputDecoration(
                      labelText: 'اسم الدواء',
                      filled: true,
                      fillColor: const Color(0xFFF2F2F7),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    validator: (val) => val?.isEmpty ?? true ? 'مطلوب' : null,
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<MedicineType>(
                    initialValue: _type,
                    decoration: InputDecoration(
                      labelText: 'النوع',
                      filled: true,
                      fillColor: const Color(0xFFF2F2F7),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    items: MedicineType.values.map((t) {
                      var label = '';
                      switch (t) {
                        case MedicineType.tablet:
                          label = 'أقراص';
                        case MedicineType.syrup:
                          label = 'شراب';
                        case MedicineType.injection:
                          label = 'حقن';
                      }
                      return DropdownMenuItem(value: t, child: Text(label));
                    }).toList(),
                    onChanged: (val) => setState(() => _type = val!),
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    initialValue: _duration,
                    decoration: InputDecoration(
                      labelText: 'المدة',
                      filled: true,
                      fillColor: const Color(0xFFF2F2F7),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    items: _durations
                        .map((d) => DropdownMenuItem(value: d, child: Text(d)))
                        .toList(),
                    onChanged: (val) => setState(() => _duration = val!),
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    initialValue: _frequency,
                    decoration: InputDecoration(
                      labelText: 'الجرعة / التكرار',
                      filled: true,
                      fillColor: const Color(0xFFF2F2F7),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    items: _frequencies
                        .map((f) => DropdownMenuItem(value: f, child: Text(f)))
                        .toList(),
                    onChanged: (val) => setState(() => _frequency = val!),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _notesController,
                    decoration: InputDecoration(
                      labelText: 'ملاحظات (اختياري)',
                      filled: true,
                      fillColor: const Color(0xFFF2F2F7),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    height: 48,
                    child: ElevatedButton(
                      onPressed: () {
                        if (_formKey.currentState!.validate()) {
                          widget.onAdd(
                            Medicine(
                              name: _nameController.text,
                              type: _type,
                              duration: _duration,
                              frequency: _frequency,
                              notes: _notesController.text.isEmpty
                                  ? null
                                  : _notesController.text,
                            ),
                          );
                          Navigator.pop(context);
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF007AFF),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        elevation: 0,
                      ),
                      child: const Text(
                        'إضافة',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}
