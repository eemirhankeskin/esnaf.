import '../content/content_models.dart';
import '../entities/career.dart';

/// NetWork. iş başvurusu şart değerlendirmesi (deterministik, AI yok).
abstract final class CareerRules {
  static bool meets(JobDef job, CareerState career) {
    return career.experienceDays >= job.minExperienceDays && career.skillOf(job.skillKey) >= job.minSkill;
  }

  static String rejectionReason(JobDef job, CareerState career) {
    final reasons = <String>[];
    if (career.experienceDays < job.minExperienceDays) {
      reasons.add('en az ${job.minExperienceDays} gün deneyim');
    }
    if (career.skillOf(job.skillKey) < job.minSkill) {
      reasons.add('${job.skillName} becerisi en az ${job.minSkill}');
    }
    if (reasons.isEmpty) return 'Profil bu ilan için uygun görünmüyor.';
    return 'Başvuru için ${reasons.join(', ')} gerekiyor.';
  }

  static int profileScore(CareerState career) {
    final skillTotal = career.skills.values.fold<int>(0, (a, b) => a + b);
    return career.experienceDays + skillTotal;
  }
}
