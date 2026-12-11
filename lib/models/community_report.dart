import 'scan_record.dart';

class CommunityReport {
  final String id;
  final String productName;
  final String category;
  final int score;
  final RatingLevel ratingLevel;
  final String oneLineSummary;
  final IngredientAnalysis analysis;
  final int upvotes;
  final bool upvoted;
  final DateTime createdAt;

  const CommunityReport({
    required this.id,
    required this.productName,
    required this.category,
    required this.score,
    required this.ratingLevel,
    required this.oneLineSummary,
    required this.analysis,
    required this.upvotes,
    required this.upvoted,
    required this.createdAt,
  });

  CommunityReport copyWith({
    int? upvotes,
    bool? upvoted,
  }) {
    return CommunityReport(
      id: id,
      productName: productName,
      category: category,
      score: score,
      ratingLevel: ratingLevel,
      oneLineSummary: oneLineSummary,
      analysis: analysis,
      upvotes: upvotes ?? this.upvotes,
      upvoted: upvoted ?? this.upvoted,
      createdAt: createdAt,
    );
  }

  /// Converts a community report into a [ScanRecord] so it can be viewed in
  /// [DetailScreen] with live local allergen & avoid-list checks.
  ScanRecord toScanRecord() {
    return ScanRecord(
      id: 'community_$id',
      productName: productName,
      score: score,
      ratingLevel: ratingLevel,
      oneLineSummary: oneLineSummary,
      imagePaths: const [],
      analysis: analysis,
      isFavorite: false,
      createdAt: createdAt,
      userNote: '来自社区匿名分享榜单',
    );
  }

  factory CommunityReport.fromJson(Map<String, dynamic> json) {
    final analysisMap = json['analysis'] is Map
        ? Map<String, dynamic>.from(json['analysis'] as Map)
        : <String, dynamic>{};
    final analysis = IngredientAnalysis.fromJson(analysisMap);
    final score = (json['score'] as num?)?.round() ?? analysis.score;
    final rating = RatingLevel.fromStringOrScore(
      json['ratingLevel']?.toString(),
      score,
    );
    final createdMs = (json['createdAt'] as num?)?.toInt() ??
        DateTime.now().millisecondsSinceEpoch;

    return CommunityReport(
      id: json['id']?.toString() ?? '',
      productName: (json['productName']?.toString().trim().isNotEmpty == true)
          ? json['productName'].toString().trim()
          : analysis.productName,
      category: (json['category']?.toString().trim().isNotEmpty == true)
          ? json['category'].toString().trim()
          : analysis.category,
      score: score,
      ratingLevel: rating,
      oneLineSummary:
          (json['oneLineSummary']?.toString().trim().isNotEmpty == true)
              ? json['oneLineSummary'].toString().trim()
              : analysis.oneLineSummary,
      analysis: analysis,
      upvotes: (json['upvotes'] as num?)?.toInt() ?? 0,
      upvoted: json['upvoted'] == true,
      createdAt: DateTime.fromMillisecondsSinceEpoch(createdMs),
    );
  }
}

class CommunityLeaderboardPage {
  final List<CommunityReport> items;
  final List<String> categories;
  final int total;

  const CommunityLeaderboardPage({
    required this.items,
    required this.categories,
    required this.total,
  });
}
