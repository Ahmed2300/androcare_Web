import 'package:elajtech/core/constants/medical_specializations.dart';
import 'package:elajtech/core/theme/apple_design.dart';
import 'package:elajtech/features/patient/home/presentation/screens/sub_specialties_screen.dart';
import 'package:flutter/material.dart';

class MedicalDepartmentsScreen extends StatelessWidget {
  const MedicalDepartmentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // Get main categories from the new hierarchy
    final categories = MedicalSpecializations.mainCategories;

    return Scaffold(
      backgroundColor: AppleColors.scaffoldBg,
      appBar: AppBar(
        title: const Text('الأقسام الطبية'),
        centerTitle: true,
        elevation: 0,
        backgroundColor: Colors.transparent,
        flexibleSpace: const DecoratedBox(
          decoration: BoxDecoration(gradient: AppleGradients.hero),
        ),
      ),
      body: ListView.builder(
        padding: const EdgeInsets.all(20),
        itemCount: categories.length,
        itemBuilder: (context, index) {
          final category = categories[index];
          final subCount = MedicalSpecializations.getSubSpecialties(
            category,
          ).length;
          final icon = MedicalSpecializations.getIcon(category);

          return Container(
            margin: const EdgeInsets.only(bottom: 20),
            decoration: BoxDecoration(
              color: AppleColors.card,
              borderRadius: BorderRadius.circular(AppleRadius.card),
              border: Border.all(color: AppleColors.border),
              boxShadow: AppleShadows.card(),
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(AppleRadius.card),
              child: InkWell(
                borderRadius: BorderRadius.circular(AppleRadius.card),
                onTap: () async {
                  await Navigator.push<void>(
                    context,
                    MaterialPageRoute<void>(
                      builder: (context) =>
                          SubSpecialtiesScreen(mainCategory: category),
                    ),
                  );
                },
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppleColors.accent.withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(icon, color: AppleColors.accent, size: 32),
                      ),
                      const SizedBox(width: 20),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              category,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 18,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '$subCount تخصصات',
                              style: const TextStyle(
                                color: AppleColors.textSecondary,
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.arrow_forward_ios,
                        color: AppleColors.textHint,
                        size: 20,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
