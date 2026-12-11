import 'package:flutter/foundation.dart';
import 'package:nutrihub/features/profile_goals/domain/biometric_profile.dart';
import 'package:nutrihub/features/profile_goals/domain/goal_guardrails.dart';
import 'package:nutrihub/features/profile_goals/domain/nutrition_calculator.dart';
import 'package:nutrihub/features/profile_goals/domain/nutrition_targets.dart';
import 'package:nutrihub/features/profile_goals/domain/profile_validation.dart';

/// Estado de edicao compartilhado entre Onboarding e a tela de Metas.
///
/// Enquanto as metas estiverem em modo `sugerido`, qualquer mudanca no perfil
/// recalcula a sugestao; ao editar um macro manualmente, a meta passa a ser
/// `personalizada` e a sugestao fica disponivel para restauracao.
class ProfileGoalsEditingModel extends ChangeNotifier {
  ProfileGoalsEditingModel({
    ProfileDraft initialDraft = const ProfileDraft(
      activityLevel: ActivityLevel.light,
      goal: GoalType.maintain,
    ),
    MacroTargets? initialTargets,
    TargetsSource initialSource = TargetsSource.suggested,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now,
       _draft = initialDraft,
       _source = initialSource {
    _recompute();
    _targets = initialTargets ?? _suggestion?.targets;
  }

  final DateTime Function() _clock;

  ProfileDraft _draft;
  MacroTargets? _targets;
  TargetsSource _source;
  BodyMetrics? _metrics;
  TargetsSuggestion? _suggestion;
  bool _isDirty = false;

  ProfileDraft get draft => _draft;
  MacroTargets? get targets => _targets;
  TargetsSource get source => _source;
  BodyMetrics? get metrics => _metrics;
  TargetsSuggestion? get suggestion => _suggestion;
  bool get isDirty => _isDirty;

  DateTime get today {
    final now = _clock();
    return DateTime(now.year, now.month, now.day);
  }

  Map<ProfileField, String> get profileErrors => _draft.validate(today: today);

  bool get isProfileValid => _metrics != null;

  List<GuardrailNotice> get notices {
    final metrics = _metrics;
    final suggestion = _suggestion;
    final targets = _targets;
    if (metrics == null || suggestion == null || targets == null) {
      return const [];
    }
    return GoalGuardrails.evaluate(
      targets: targets,
      metrics: metrics,
      suggestion: suggestion,
    );
  }

  bool get canSave =>
      _metrics != null && _targets != null && GoalGuardrails.canSave(notices);

  /// A sugestao atual difere das metas em edicao (perfil mudou ou edicao manual).
  bool get suggestionDiffers {
    final suggestion = _suggestion;
    return suggestion != null && suggestion.targets != _targets;
  }

  void updateDraft(ProfileDraft draft) {
    _draft = draft;
    _isDirty = true;
    _recompute();
    if (_source == TargetsSource.suggested && _suggestion != null) {
      _targets = _suggestion!.targets;
    }
    notifyListeners();
  }

  void editTargets(MacroTargets targets) {
    if (targets == _targets) {
      return;
    }
    _targets = targets;
    _source = TargetsSource.manual;
    _isDirty = true;
    notifyListeners();
  }

  void restoreSuggestion() {
    final suggestion = _suggestion;
    if (suggestion == null) {
      return;
    }
    _targets = suggestion.targets;
    _source = TargetsSource.suggested;
    _isDirty = true;
    notifyListeners();
  }

  void markSaved() {
    _isDirty = false;
    notifyListeners();
  }

  void _recompute() {
    _metrics = _draft.toBodyMetrics(today: today);
    final metrics = _metrics;
    _suggestion = metrics == null ? null : NutritionCalculator.suggest(metrics);
  }
}
