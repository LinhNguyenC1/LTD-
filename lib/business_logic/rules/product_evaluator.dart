import 'allergy_evaluator.dart';
import 'nutrition_evaluator.dart';

class ProductEvaluationResult {
  final List<String> allergenViolations;
  final List<String> nutritionViolations;
  final String evaluationStatus;
  final String violationReasons;

  const ProductEvaluationResult({
    required this.allergenViolations,
    required this.nutritionViolations,
    required this.evaluationStatus,
    required this.violationReasons,
  });
}

class ProductEvaluator {
  static ProductEvaluationResult evaluate({
    required List<String> userAllergens,
    required Map<String, double> userTargets,
    required String? ingredientsText,
    List<String>? allergensTags,
    Map<String, dynamic>? nutritionData,
    bool isIncomplete = false,
    List<String> missingFields = const [],
  }) {
    final allergenViolations = AllergyEvaluator.evaluate(
      userAllergens: userAllergens,
      ingredientsText: ingredientsText,
      allergensTags: allergensTags,
    );

    final nutritionViolations = (nutritionData != null && nutritionData.isNotEmpty)
        ? NutritionEvaluator.evaluate(
            targets: userTargets,
            actualData: nutritionData,
          )
        : <String>[];

    final hasAllergenViolation = allergenViolations.isNotEmpty;
    final hasNutritionViolation = nutritionViolations.isNotEmpty;
    final hasInsufficientData =
        !hasAllergenViolation && !hasNutritionViolation && isIncomplete;

    final String evaluationStatus = hasAllergenViolation
        ? 'VIOLATION'
        : (hasNutritionViolation
            ? 'WARNING'
            : (hasInsufficientData ? 'INSUFFICIENT_DATA' : 'SAFE'));

    final String violationReasons = hasAllergenViolation
        ? 'Chứa chất dị ứng: ${allergenViolations.join(', ')}'
        : (hasNutritionViolation
            ? nutritionViolations.join('; ')
            : (hasInsufficientData
                ? (missingFields.isNotEmpty
                    ? 'Thiếu dữ liệu (${missingFields.join(', ')}) nên chưa thể kết luận.'
                    : 'Thiếu dữ liệu thành phần hoặc dinh dưỡng nên chưa thể kết luận.')
                : 'Đủ dữ liệu, không ghi nhận vi phạm tiêu chí trong hồ sơ.'));

    return ProductEvaluationResult(
      allergenViolations: allergenViolations,
      nutritionViolations: nutritionViolations,
      evaluationStatus: evaluationStatus,
      violationReasons: violationReasons,
    );
  }
}
