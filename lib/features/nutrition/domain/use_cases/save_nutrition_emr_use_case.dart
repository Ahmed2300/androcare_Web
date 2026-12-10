import 'package:dartz/dartz.dart';
import 'package:elajtech/core/errors/failures.dart';
import 'package:elajtech/features/nutrition/domain/entities/nutrition_emr_entity.dart';
import 'package:elajtech/features/nutrition/domain/repositories/nutrition_emr_repository.dart';
import 'package:injectable/injectable.dart';

@lazySingleton
class SaveNutritionEMRUseCase {
  const SaveNutritionEMRUseCase(this._repository);

  final NutritionEMRRepository _repository;

  Future<Either<Failure, void>> call(NutritionEMREntity emr) =>
      _repository.saveEMR(emr);
}
