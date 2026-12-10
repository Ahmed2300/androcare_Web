import 'package:elajtech/core/constants/app_colors.dart';
import 'package:elajtech/features/auth/providers/auth_provider.dart';
import 'package:elajtech/features/packages/domain/entities/package_document_entity.dart';
import 'package:elajtech/features/packages/domain/entities/patient_package_entity.dart';
import 'package:elajtech/features/packages/presentation/providers/admin_patient_packages_provider.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Bottom sheet to upload a medical document to a patient package.
class AdminDocumentUploadBottomSheet extends ConsumerStatefulWidget {
  const AdminDocumentUploadBottomSheet({
    required this.patientPackage,
    super.key,
  });

  final PatientPackageEntity patientPackage;

  @override
  ConsumerState<AdminDocumentUploadBottomSheet> createState() =>
      _AdminDocumentUploadBottomSheetState();
}

class _AdminDocumentUploadBottomSheetState
    extends ConsumerState<AdminDocumentUploadBottomSheet> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();

  DocumentType _selectedType = DocumentType.other;
  String? _selectedServiceId;
  String? _localFilePath;
  String? _fileName;

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
    );
    if (result != null && result.files.single.path != null) {
      final file = result.files.single;
      // Max size: 5MB
      if (file.size > 5 * 1024 * 1024) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('حجم الملف كبير جداً. الحد الأقصى هو 5 ميجا بايت.'),
              backgroundColor: AppColors.error,
            ),
          );
        }
        return;
      }

      setState(() {
        _localFilePath = file.path;
        _fileName = file.name;
      });
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_localFilePath == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('الرجاء اختيار ملف للرفع')),
      );
      return;
    }

    final currentAdmin = ref.read(authProvider).user;
    if (currentAdmin == null) return;
    final adminId = currentAdmin.id;

    final success = await ref
        .read(adminPatientPackageWriteProvider.notifier)
        .uploadDocument(
          localFilePath: _localFilePath!,
          patientId: widget.patientPackage.patientId,
          patientPackageId: widget.patientPackage.id,
          packageId: widget.patientPackage.packageId,
          clinicId: widget.patientPackage.clinicId,
          documentType: _selectedType,
          title: _titleController.text.trim(),
          description: _descriptionController.text.trim().isEmpty
              ? null
              : _descriptionController.text.trim(),
          serviceId: _selectedServiceId,
          uploadedByUserId: adminId,
          uploadedByRole: 'ADMIN',
        );

    if (success && mounted) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم رفع المستند بنجاح')),
      );
      return;
    }

    if (mounted) {
      final writeState = ref.read(adminPatientPackageWriteProvider);
      final message = writeState is AsyncError
          ? _humanizeError(writeState.error)
          : 'تعذر رفع المستند. حاول مرة أخرى.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  String _humanizeError(Object? error) {
    final message = (error?.toString() ?? '').toLowerCase();
    if (message.contains('permission-denied') ||
        message.contains('storage/unauthorized')) {
      return 'ليس لديك صلاحية لرفع المستند لهذا المريض.';
    }
    if (message.contains('size')) {
      return 'حجم الملف يتجاوز الحد المسموح.';
    }
    return (error?.toString() ?? 'تعذر رفع المستند.').replaceAll(
      'Exception: ',
      '',
    );
  }

  @override
  Widget build(BuildContext context) {
    final writeState = ref.watch(adminPatientPackageWriteProvider);
    final isLoading = writeState is AsyncLoading;

    // Build the list of services from packageServices (friendly names)
    final availableServices = widget.patientPackage.packageServices;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        decoration: BoxDecoration(
          color: AppColors.surfaceLight,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.1),
              blurRadius: 10,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'رفع مستند جديد',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Title
                TextFormField(
                  controller: _titleController,
                  decoration: const InputDecoration(
                    labelText: 'عنوان المستند',
                    border: OutlineInputBorder(),
                  ),
                  validator: (val) =>
                      val == null || val.isEmpty ? 'مطلوب' : null,
                  enabled: !isLoading,
                ),
                const SizedBox(height: 16),

                // Type
                DropdownButtonFormField<DocumentType>(
                  initialValue: _selectedType,
                  decoration: const InputDecoration(
                    labelText: 'نوع المستند',
                    border: OutlineInputBorder(),
                  ),
                  items: DocumentType.values
                      .map(
                        (t) => DropdownMenuItem(
                          value: t,
                          child: Text(t.arabicLabel),
                        ),
                      )
                      .toList(),
                  onChanged: isLoading
                      ? null
                      : (val) {
                          if (val != null) setState(() => _selectedType = val);
                        },
                ),
                const SizedBox(height: 16),

                // Description
                TextFormField(
                  controller: _descriptionController,
                  decoration: const InputDecoration(
                    labelText: 'وصف / ملاحظات (اختياري)',
                    border: OutlineInputBorder(),
                  ),
                  maxLines: 2,
                  enabled: !isLoading,
                ),
                const SizedBox(height: 16),

                // Service ID
                if (availableServices.isNotEmpty)
                  DropdownButtonFormField<String?>(
                    initialValue: _selectedServiceId,
                    decoration: const InputDecoration(
                      labelText: 'ربط بخدمة (اختياري)',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        child: Text('بدون ربط بخدمة'),
                      ),
                      ...availableServices.map(
                        (service) => DropdownMenuItem(
                          value: service.serviceId,
                          child: Text(service.displayName),
                        ),
                      ),
                    ],
                    onChanged: isLoading
                        ? null
                        : (val) => setState(() => _selectedServiceId = val),
                  ),
                if (availableServices.isNotEmpty) const SizedBox(height: 16),

                // File Picker
                OutlinedButton.icon(
                  onPressed: isLoading ? null : _pickFile,
                  icon: const Icon(Icons.attach_file),
                  label: Text(_fileName ?? 'اختيار ملف (PDF, JPG, PNG)'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                ),
                const SizedBox(height: 24),

                // Submit
                ElevatedButton(
                  onPressed: isLoading ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Text('رفع المستند'),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
