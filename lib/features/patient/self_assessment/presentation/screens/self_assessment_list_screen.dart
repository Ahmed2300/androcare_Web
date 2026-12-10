import 'package:elajtech/core/theme/apple_design.dart';
import 'package:elajtech/features/patient/self_assessment/data/quiz_data.dart';
import 'package:elajtech/features/patient/self_assessment/presentation/screens/quiz_screen.dart';
import 'package:flutter/material.dart';

class SelfAssessmentListScreen extends StatelessWidget {
  const SelfAssessmentListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final quizzes = [
      QuizData.maleFertilityDelayQuiz,
      QuizData.stiExposureRiskQuiz,
      QuizData.prematureEjaculationQuiz,
      QuizData.ipssQuiz,
      QuizData.iief5Quiz,
      QuizData.adamQuiz,
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('قيم نفسك'), centerTitle: true),
      body: ListView.builder(
        padding: const EdgeInsets.only(
          left: 24,
          right: 24,
          top: 24,
          bottom: 100,
        ),
        itemCount: quizzes.length,
        itemBuilder: (context, index) {
          final quiz = quizzes[index];
          return Container(
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(
              color: AppleColors.card,
              borderRadius: BorderRadius.circular(AppleRadius.listCard),
              border: Border.all(color: AppleColors.border),
              boxShadow: AppleShadows.listCard(),
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(AppleRadius.listCard),
              child: InkWell(
                onTap: () async {
                  await Navigator.push<void>(
                    context,
                    MaterialPageRoute<void>(
                      builder: (context) => QuizScreen(quiz: quiz),
                    ),
                  );
                },
                borderRadius: BorderRadius.circular(AppleRadius.listCard),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppleColors.accent.withValues(alpha: 0.1),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.assignment_turned_in,
                              color: AppleColors.accent,
                              size: 28,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Text(
                              quiz.title,
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                          ),
                          const Icon(
                            Icons.arrow_forward_ios,
                            size: 16,
                            color: AppleColors.textHint,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        quiz.description,
                        style: Theme.of(context).textTheme.bodyMedium
                            ?.copyWith(
                              color: AppleColors.textSecondary,
                              height: 1.5,
                            ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          const Icon(
                            Icons.format_list_bulleted,
                            size: 16,
                            color: AppleColors.accent,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${quiz.questions.length} أسئلة',
                            style: const TextStyle(
                              color: AppleColors.accent,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const Spacer(),
                          const Text(
                            'ابدأ الاختبار',
                            style: TextStyle(
                              color: AppleColors.accent,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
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
