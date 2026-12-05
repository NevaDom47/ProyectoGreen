import 'package:flutter/foundation.dart';

/// Modelo inmutable de noticia agropecuaria proveniente de las 5 fuentes dominicanas oficiales.
@immutable
class MarketNewsItem {
  final String id;
  final String title;
  final String summary;
  final String sourceName;
  final String sourceSlug;
  final String sourceUrl;
  final String publishedAt;
  final String category; // 'Frutas', 'Vegetales', 'Granos', 'Pecuarios', 'Comercialización', 'Clima'
  final List<String> relatedProducts;
  final String imageUrl;
  final int readTimeMinutes;

  const MarketNewsItem({
    required this.id,
    required this.title,
    required this.summary,
    required this.sourceName,
    this.sourceSlug = '',
    required this.sourceUrl,
    required this.publishedAt,
    required this.category,
    required this.relatedProducts,
    required this.imageUrl,
    this.readTimeMinutes = 3,
  });

  factory MarketNewsItem.fromJson(Map<String, dynamic> json) {
    final rawRelated = json['related_products'] ?? json['relatedProducts'];
    final List<String> parsedRelated = rawRelated is List
        ? rawRelated.map((e) => e.toString()).toList()
        : const [];

    return MarketNewsItem(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      summary: json['summary']?.toString() ?? '',
      sourceName:
          json['source_name']?.toString() ?? json['sourceName']?.toString() ?? '',
      sourceSlug:
          json['source_slug']?.toString() ?? json['sourceSlug']?.toString() ?? '',
      sourceUrl:
          json['source_url']?.toString() ?? json['sourceUrl']?.toString() ?? '',
      publishedAt: _formatPublishedLabel(
        json['published_at']?.toString() ?? json['publishedAt']?.toString() ?? '',
      ),
      category: json['category']?.toString() ?? 'Comercialización',
      relatedProducts: parsedRelated,
      imageUrl:
          json['image_url']?.toString() ?? json['imageUrl']?.toString() ?? '',
      readTimeMinutes:
          (json['read_time_minutes'] as num?)?.toInt() ??
          (json['readTimeMinutes'] as num?)?.toInt() ??
          3,
    );
  }

  static String _formatPublishedLabel(String raw) {
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return raw;
    const months = [
      'ene', 'feb', 'mar', 'abr', 'may', 'jun',
      'jul', 'ago', 'sep', 'oct', 'nov', 'dic',
    ];
    final local = parsed.toLocal();
    return '${local.day} ${months[local.month - 1]} ${local.year}';
  }

  MarketNewsItem copyWith({
    String? id,
    String? title,
    String? summary,
    String? sourceName,
    String? sourceSlug,
    String? sourceUrl,
    String? publishedAt,
    String? category,
    List<String>? relatedProducts,
    String? imageUrl,
    int? readTimeMinutes,
  }) {
    return MarketNewsItem(
      id: id ?? this.id,
      title: title ?? this.title,
      summary: summary ?? this.summary,
      sourceName: sourceName ?? this.sourceName,
      sourceSlug: sourceSlug ?? this.sourceSlug,
      sourceUrl: sourceUrl ?? this.sourceUrl,
      publishedAt: publishedAt ?? this.publishedAt,
      category: category ?? this.category,
      relatedProducts: relatedProducts ?? this.relatedProducts,
      imageUrl: imageUrl ?? this.imageUrl,
      readTimeMinutes: readTimeMinutes ?? this.readTimeMinutes,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'summary': summary,
      'sourceName': sourceName,
      'sourceSlug': sourceSlug,
      'sourceUrl': sourceUrl,
      'publishedAt': publishedAt,
      'category': category,
      'relatedProducts': relatedProducts,
      'imageUrl': imageUrl,
      'readTimeMinutes': readTimeMinutes,
    };
  }
}
