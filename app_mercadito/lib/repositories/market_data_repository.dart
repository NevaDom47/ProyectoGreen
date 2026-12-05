import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/market_news_model.dart';
import '../models/market_price_model.dart';

/// Contrato abstracto para consumo de precios oficiales y noticias agropecuarias.
abstract class IMarketDataRepository {
  Future<MarketPriceSnapshot> fetchLatestPrices();

  Future<List<MarketPriceHistoryPoint>> fetchPriceHistory({
    required String productCode,
    required bool isWholesale,
  });

  Future<List<MarketNewsItem>> fetchLatestNews({
    String? category,
    int limit = 30,
  });

  MarketPriceSnapshot getSeedPrices();

  List<MarketNewsItem> getSeedNews();
}

/// Implementación local con los datos oficiales del boletín 2026-11-25
/// del Ministerio de Agricultura RD y las 5 fuentes de noticias dominicanas.
class SeedMarketDataRepository implements IMarketDataRepository {
  const SeedMarketDataRepository();

  static const MarketPriceReportMeta _seedMeta = MarketPriceReportMeta(
    reportDate: '2026-11-25',
    usdExchangeRate: 60.53,
    sourceName: 'Ministerio de Agricultura RD',
    isRemote: false,
  );

  static const List<MarketPriceGroup> _seedGroups = [
    // --- CEREALES ---
    MarketPriceGroup(
      id: 'arroz',
      name: 'Arroz',
      category: 'Cereales',
      imageUrl: 'https://images.unsplash.com/photo-1586201375761-83865001e31c?w=200',
      iconKey: 'grain',
      variants: [
        MarketPriceVariant(
          id: 'ma-arr-01',
          code: 'MA-ARR-01',
          parentGroup: 'Arroz',
          name: 'Arroz (Súper Selecto), primera',
          category: 'Cereales',
          retailUnit: 'lb',
          wholesaleUnit: 'Saco/100 lb',
          retailVariationPct: 1.4,
          wholesaleVariationPct: 0.8,
          retailMarketPrices: {
            'Mercado Nuevo': 39.00,
            'CONAPROPE': 40.00,
            'Los Mina': 40.00,
            'Villa Consuelo': 40.00,
            'Cristo Rey': 40.00,
            'MERCADOM': 40.00,
            'Supermercados': 46.83,
          },
          wholesaleMarketPrices: {
            'Mercado Nuevo': 3700.00,
          },
        ),
        MarketPriceVariant(
          id: 'ma-arr-02',
          code: 'MA-ARR-02',
          parentGroup: 'Arroz',
          name: 'Arroz (Selecto), primera',
          category: 'Cereales',
          retailUnit: 'lb',
          wholesaleUnit: 'Saco/125 lb',
          retailVariationPct: -0.4,
          wholesaleVariationPct: 0.0,
          retailMarketPrices: {
            'Mercado Nuevo': 36.00,
            'CONAPROPE': 36.00,
            'Los Mina': 37.00,
            'Villa Consuelo': 37.00,
            'Cristo Rey': 37.00,
            'MERCADOM': 38.00,
            'Supermercados': 44.40,
          },
          wholesaleMarketPrices: {
            'Mercado Nuevo': 4200.00,
          },
        ),
        MarketPriceVariant(
          id: 'ma-arr-03',
          code: 'MA-ARR-03',
          parentGroup: 'Arroz',
          name: 'Arroz (Superior), primera',
          category: 'Cereales',
          retailUnit: 'lb',
          wholesaleUnit: 'Saco/125 lb',
          retailVariationPct: 0.2,
          wholesaleVariationPct: -0.5,
          retailMarketPrices: {
            'Mercado Nuevo': 32.00,
            'CONAPROPE': 33.00,
            'Los Mina': 34.00,
            'Villa Consuelo': 35.00,
            'Cristo Rey': 33.00,
            'MERCADOM': 35.00,
            'Supermercados': 33.90,
          },
          wholesaleMarketPrices: {
            'Mercado Nuevo': 3300.00,
          },
        ),
      ],
    ),
    MarketPriceGroup(
      id: 'maiz',
      name: 'Maíz',
      category: 'Cereales',
      iconKey: 'eco',
      variants: [
        MarketPriceVariant(
          id: 'ma-mai-01',
          code: 'MA-MAI-01',
          parentGroup: 'Maíz',
          name: 'Maíz amarillo (Francés Largo), primera',
          category: 'Cereales',
          retailUnit: 'lb',
          wholesaleUnit: 'Saco/100 lb',
          retailVariationPct: 0.0,
          wholesaleVariationPct: 1.1,
          retailMarketPrices: {
            'Mercado Nuevo': 25.00,
            'CONAPROPE': 25.00,
            'Los Mina': 25.00,
            'Villa Consuelo': 25.00,
            'Cristo Rey': 25.00,
            'MERCADOM': null,
            'Supermercados': null,
          },
          wholesaleMarketPrices: {
            'Mercado Nuevo': 1800.00,
          },
        ),
      ],
    ),

    // --- LEGUMINOSAS ---
    MarketPriceGroup(
      id: 'habichuela',
      name: 'Habichuela',
      category: 'Leguminosas',
      iconKey: 'grass',
      variants: [
        MarketPriceVariant(
          id: 'ma-hab-01',
          code: 'MA-HAB-01',
          parentGroup: 'Habichuela',
          name: 'Habichuela roja (Yacomelo), primera',
          category: 'Leguminosas',
          retailUnit: 'lb',
          wholesaleUnit: 'Saco/100 lb',
          retailVariationPct: 1.9,
          wholesaleVariationPct: 1.5,
          retailMarketPrices: {
            'Mercado Nuevo': 75.00,
            'CONAPROPE': 80.00,
            'Los Mina': 75.00,
            'Villa Consuelo': 70.00,
            'Cristo Rey': 75.00,
            'MERCADOM': 75.00,
            'Supermercados': 90.67,
          },
          wholesaleMarketPrices: {
            'Mercado Nuevo': 6000.00,
          },
        ),
        MarketPriceVariant(
          id: 'ma-hab-02',
          code: 'MA-HAB-02',
          parentGroup: 'Habichuela',
          name: 'Habichuela negra (Arroyo loro negro), primera',
          category: 'Leguminosas',
          retailUnit: 'lb',
          wholesaleUnit: 'Saco/100 lb',
          retailVariationPct: -0.8,
          wholesaleVariationPct: 0.0,
          retailMarketPrices: {
            'Mercado Nuevo': 55.00,
            'CONAPROPE': 55.00,
            'Los Mina': 55.00,
            'Villa Consuelo': 55.00,
            'Cristo Rey': 55.00,
            'MERCADOM': 50.00,
            'Supermercados': 67.50,
          },
          wholesaleMarketPrices: {
            'Mercado Nuevo': 4800.00,
          },
        ),
        MarketPriceVariant(
          id: 'ma-hab-03',
          code: 'MA-HAB-03',
          parentGroup: 'Habichuela',
          name: 'Habichuela blanca (Importada), primera',
          category: 'Leguminosas',
          retailUnit: 'lb',
          wholesaleUnit: 'Saco/100 lb',
          retailVariationPct: 0.6,
          wholesaleVariationPct: 0.5,
          retailMarketPrices: {
            'Mercado Nuevo': 60.00,
            'CONAPROPE': 70.00,
            'Los Mina': 60.00,
            'Villa Consuelo': 60.00,
            'Cristo Rey': 60.00,
            'MERCADOM': 60.00,
            'Supermercados': 70.33,
          },
          wholesaleMarketPrices: {
            'Mercado Nuevo': 5300.00,
          },
        ),
      ],
    ),
    MarketPriceGroup(
      id: 'guandul',
      name: 'Guandul',
      category: 'Leguminosas',
      iconKey: 'grass',
      variants: [
        MarketPriceVariant(
          id: 'ma-gua-01',
          code: 'MA-GUA-01',
          parentGroup: 'Guandul',
          name: 'Guandul (Verde en grano)',
          category: 'Leguminosas',
          retailUnit: 'lb',
          wholesaleUnit: 'lb',
          retailVariationPct: 2.3,
          retailMarketPrices: {
            'Mercado Nuevo': 235.00,
            'CONAPROPE': 260.00,
            'Los Mina': 250.00,
            'Villa Consuelo': 200.00,
            'Cristo Rey': 160.00,
            'MERCADOM': 170.00,
            'Supermercados': null,
          },
        ),
        MarketPriceVariant(
          id: 'ma-gua-02',
          code: 'MA-GUA-02',
          parentGroup: 'Guandul',
          name: 'Guandul (Verde en Vaina), segunda',
          category: 'Leguminosas',
          retailUnit: 'lb',
          wholesaleUnit: 'Saco/100 lb',
          retailVariationPct: 0.0,
          wholesaleVariationPct: 0.0,
          retailMarketPrices: {
            'Mercado Nuevo': 40.00,
          },
          wholesaleMarketPrices: {
            'Mercado Nuevo': 3800.00,
          },
        ),
      ],
    ),

    // --- RAÍCES Y TUBÉRCULOS ---
    MarketPriceGroup(
      id: 'papa',
      name: 'Papa',
      category: 'Raíces y Tubérculos',
      imageUrl: 'https://images.unsplash.com/photo-1518977676601-b53f82aba655?w=200',
      iconKey: 'nature',
      variants: [
        MarketPriceVariant(
          id: 'ma-pap-01',
          code: 'MA-PAP-01',
          parentGroup: 'Papa',
          name: 'Papa (Granola), primera',
          category: 'Raíces y Tubérculos',
          retailUnit: 'lb',
          wholesaleUnit: 'Kilo',
          retailVariationPct: -1.1,
          wholesaleVariationPct: -0.9,
          retailMarketPrices: {
            'Mercado Nuevo': 45.00,
            'CONAPROPE': 45.00,
            'Los Mina': 40.00,
            'Villa Consuelo': 50.00,
            'Cristo Rey': 50.00,
            'MERCADOM': 40.00,
            'Supermercados': null,
          },
          wholesaleMarketPrices: {
            'Mercado Nuevo': 79.00,
          },
        ),
      ],
    ),
    MarketPriceGroup(
      id: 'batata',
      name: 'Batata',
      category: 'Raíces y Tubérculos',
      iconKey: 'nature',
      variants: [
        MarketPriceVariant(
          id: 'ma-bat-01',
          code: 'MA-BAT-01',
          parentGroup: 'Batata',
          name: 'Batata (Tifey), segunda',
          category: 'Raíces y Tubérculos',
          retailUnit: 'lb',
          wholesaleUnit: 'Quintal',
          retailVariationPct: 1.2,
          wholesaleVariationPct: 0.7,
          retailMarketPrices: {
            'Mercado Nuevo': 35.00,
            'CONAPROPE': 50.00,
            'Los Mina': 40.00,
            'Villa Consuelo': 50.00,
            'Cristo Rey': 40.00,
            'MERCADOM': 45.00,
            'Supermercados': 48.50,
          },
          wholesaleMarketPrices: {
            'Mercado Nuevo': 3300.00,
          },
        ),
      ],
    ),
    MarketPriceGroup(
      id: 'yautia',
      name: 'Yautía',
      category: 'Raíces y Tubérculos',
      iconKey: 'nature',
      variants: [
        MarketPriceVariant(
          id: 'ma-yau-01',
          code: 'MA-YAU-01',
          parentGroup: 'Yautía',
          name: 'Yautía (Amarilla)',
          category: 'Raíces y Tubérculos',
          retailUnit: 'lb',
          wholesaleUnit: 'Quintal',
          retailVariationPct: 2.0,
          wholesaleVariationPct: 1.5,
          retailMarketPrices: {
            'Mercado Nuevo': 100.00,
            'CONAPROPE': 100.00,
            'Los Mina': 100.00,
            'Villa Consuelo': 120.00,
            'Cristo Rey': 120.00,
            'MERCADOM': 110.00,
            'Supermercados': 98.00,
          },
          wholesaleMarketPrices: {
            'Mercado Nuevo': 10000.00,
          },
        ),
        MarketPriceVariant(
          id: 'ma-yau-02',
          code: 'MA-YAU-02',
          parentGroup: 'Yautía',
          name: 'Yautía (Blanca), primera',
          category: 'Raíces y Tubérculos',
          retailUnit: 'lb',
          wholesaleUnit: 'Quintal',
          retailVariationPct: 0.9,
          wholesaleVariationPct: 0.5,
          retailMarketPrices: {
            'Mercado Nuevo': 95.00,
            'CONAPROPE': 105.00,
            'Los Mina': 100.00,
            'Villa Consuelo': 100.00,
            'Cristo Rey': 100.00,
            'MERCADOM': 100.00,
            'Supermercados': 98.00,
          },
          wholesaleMarketPrices: {
            'Mercado Nuevo': 9000.00,
          },
        ),
        MarketPriceVariant(
          id: 'ma-yau-03',
          code: 'MA-YAU-03',
          parentGroup: 'Yautía',
          name: 'Yautía (Coco), primera',
          category: 'Raíces y Tubérculos',
          retailUnit: 'lb',
          wholesaleUnit: 'Quintal',
          retailVariationPct: -0.6,
          wholesaleVariationPct: 0.0,
          retailMarketPrices: {
            'Mercado Nuevo': 45.00,
            'CONAPROPE': 55.00,
            'Los Mina': 45.00,
            'Villa Consuelo': 50.00,
            'Cristo Rey': 55.00,
            'MERCADOM': 50.00,
            'Supermercados': 98.00,
          },
          wholesaleMarketPrices: {
            'Mercado Nuevo': 3800.00,
          },
        ),
      ],
    ),
    MarketPriceGroup(
      id: 'yuca',
      name: 'Yuca',
      category: 'Raíces y Tubérculos',
      iconKey: 'nature',
      variants: [
        MarketPriceVariant(
          id: 'ma-yuc-01',
          code: 'MA-YUC-01',
          parentGroup: 'Yuca',
          name: 'Yuca (Bilin), primera',
          category: 'Raíces y Tubérculos',
          retailUnit: 'lb',
          wholesaleUnit: 'Quintal',
          retailVariationPct: -1.4,
          wholesaleVariationPct: -1.0,
          retailMarketPrices: {
            'Mercado Nuevo': 30.00,
            'CONAPROPE': 35.00,
            'Los Mina': 33.00,
            'Villa Consuelo': 35.00,
            'Cristo Rey': 35.00,
            'MERCADOM': 30.00,
            'Supermercados': null,
          },
          wholesaleMarketPrices: {
            'Mercado Nuevo': 2200.00,
          },
        ),
      ],
    ),

    // --- MUSÁCEAS ---
    MarketPriceGroup(
      id: 'platano',
      name: 'Plátano',
      category: 'Musáceas',
      iconKey: 'spa',
      variants: [
        MarketPriceVariant(
          id: 'ma-pla-01',
          code: 'MA-PLA-01',
          parentGroup: 'Plátano',
          name: 'Plátano (Macho x Hembra), grande',
          category: 'Musáceas',
          retailUnit: 'Unidad',
          wholesaleUnit: 'Ciento',
          retailVariationPct: 1.7,
          wholesaleVariationPct: 2.2,
          retailMarketPrices: {
            'Mercado Nuevo': 30.00,
            'CONAPROPE': 30.00,
            'Los Mina': 30.00,
            'Villa Consuelo': 30.00,
            'Cristo Rey': 32.00,
            'MERCADOM': 30.00,
            'Supermercados': 27.00,
          },
          wholesaleMarketPrices: {
            'Mercado Nuevo': 2800.00,
          },
        ),
        MarketPriceVariant(
          id: 'ma-pla-02',
          code: 'MA-PLA-02',
          parentGroup: 'Plátano',
          name: 'Plátano (Macho x Hembra), mediano',
          category: 'Musáceas',
          retailUnit: 'Unidad',
          wholesaleUnit: 'Ciento',
          retailVariationPct: 0.8,
          wholesaleVariationPct: 1.0,
          retailMarketPrices: {
            'Mercado Nuevo': 27.00,
            'CONAPROPE': 25.00,
            'Los Mina': 27.00,
            'Villa Consuelo': 25.00,
            'Cristo Rey': 25.00,
            'MERCADOM': 27.00,
            'Supermercados': 27.00,
          },
          wholesaleMarketPrices: {
            'Mercado Nuevo': 2800.00,
          },
        ),
        MarketPriceVariant(
          id: 'ma-pla-03',
          code: 'MA-PLA-03',
          parentGroup: 'Plátano',
          name: 'Plátano (FHIA-20), primera (mediano)',
          category: 'Musáceas',
          retailUnit: 'Unidad',
          wholesaleUnit: 'Ciento',
          retailVariationPct: -2.0,
          wholesaleVariationPct: -1.5,
          retailMarketPrices: {
            'Mercado Nuevo': 12.00,
            'MERCADOM': 10.00,
          },
          wholesaleMarketPrices: {
            'Mercado Nuevo': 1100.00,
          },
        ),
      ],
    ),
    MarketPriceGroup(
      id: 'guineo',
      name: 'Guineo',
      category: 'Musáceas',
      iconKey: 'spa',
      variants: [
        MarketPriceVariant(
          id: 'ma-gui-01',
          code: 'MA-GUI-01',
          parentGroup: 'Guineo',
          name: 'Guineo verde (Johnson), primera',
          category: 'Musáceas',
          retailUnit: 'Unidad',
          wholesaleUnit: 'Ciento',
          retailVariationPct: 0.0,
          wholesaleVariationPct: 0.0,
          retailMarketPrices: {
            'Mercado Nuevo': 9.00,
            'CONAPROPE': 9.00,
            'Los Mina': 9.00,
            'Villa Consuelo': 9.00,
            'Cristo Rey': 10.00,
            'MERCADOM': 8.00,
            'Supermercados': 9.00,
          },
          wholesaleMarketPrices: {
            'Mercado Nuevo': 700.00,
          },
        ),
      ],
    ),

    // --- HORTALIZAS ---
    MarketPriceGroup(
      id: 'tomate',
      name: 'Tomate',
      category: 'Hortalizas',
      imageUrl: 'https://images.unsplash.com/photo-1592924357228-91a4daadcfea?w=200',
      iconKey: 'local_florist',
      variants: [
        MarketPriceVariant(
          id: 'ma-tom-01',
          code: 'MA-TOM-01',
          parentGroup: 'Tomate',
          name: 'Tomate (Ensalada), (Wolter), Invernadero',
          category: 'Hortalizas',
          retailUnit: 'lb',
          wholesaleUnit: 'Huacal/45 lb',
          retailVariationPct: -1.8,
          wholesaleVariationPct: -2.5,
          retailMarketPrices: {
            'Mercado Nuevo': 45.00,
            'CONAPROPE': 70.00,
            'Los Mina': 50.00,
            'Villa Consuelo': 60.00,
            'Cristo Rey': 65.00,
            'MERCADOM': 65.00,
            'Supermercados': 46.33,
          },
          wholesaleMarketPrices: {
            'Mercado Nuevo': 1100.00,
          },
        ),
        MarketPriceVariant(
          id: 'ma-tom-02',
          code: 'MA-TOM-02',
          parentGroup: 'Tomate',
          name: 'Tomate (Bugalú), primera',
          category: 'Hortalizas',
          retailUnit: 'lb',
          wholesaleUnit: 'Huacal/45 lb',
          retailVariationPct: -3.2,
          wholesaleVariationPct: -4.0,
          retailMarketPrices: {
            'Mercado Nuevo': 25.00,
            'CONAPROPE': 60.00,
            'Los Mina': 40.00,
            'Villa Consuelo': 40.00,
            'Cristo Rey': 40.00,
            'MERCADOM': 35.00,
            'Supermercados': 46.33,
          },
          wholesaleMarketPrices: {
            'Mercado Nuevo': 550.00,
          },
        ),
      ],
    ),
    MarketPriceGroup(
      id: 'cebolla',
      name: 'Cebolla',
      category: 'Hortalizas',
      iconKey: 'local_florist',
      variants: [
        MarketPriceVariant(
          id: 'ma-ceb-01',
          code: 'MA-CEB-01',
          parentGroup: 'Cebolla',
          name: 'Cebolla roja (Ciban), pequeña',
          category: 'Hortalizas',
          retailUnit: 'lb',
          wholesaleUnit: 'Saco/50 lb',
          retailVariationPct: 1.5,
          wholesaleVariationPct: 1.1,
          retailMarketPrices: {
            'Mercado Nuevo': 45.00,
            'CONAPROPE': 60.00,
            'Los Mina': 55.00,
            'Villa Consuelo': 55.00,
            'Cristo Rey': 55.00,
            'MERCADOM': 50.00,
            'Supermercados': 48.33,
          },
          wholesaleMarketPrices: {
            'Mercado Nuevo': 2000.00,
          },
        ),
        MarketPriceVariant(
          id: 'ma-ceb-02',
          code: 'MA-CEB-02',
          parentGroup: 'Cebolla',
          name: 'Cebolla amarilla (Importada), primera',
          category: 'Hortalizas',
          retailUnit: 'lb',
          wholesaleUnit: 'Saco/50 lb',
          retailVariationPct: 0.0,
          wholesaleVariationPct: 0.0,
          retailMarketPrices: {
            'Mercado Nuevo': 45.00,
            'CONAPROPE': 55.00,
            'Los Mina': 50.00,
            'Villa Consuelo': 60.00,
            'Cristo Rey': 50.00,
            'MERCADOM': 50.00,
            'Supermercados': 50.00,
          },
          wholesaleMarketPrices: {
            'Mercado Nuevo': 1700.00,
          },
        ),
      ],
    ),
    MarketPriceGroup(
      id: 'aji',
      name: 'Ají',
      category: 'Hortalizas',
      iconKey: 'local_florist',
      variants: [
        MarketPriceVariant(
          id: 'ma-aji-01',
          code: 'MA-AJI-01',
          parentGroup: 'Ají',
          name: 'Ají (Cubanela), verde, primera',
          category: 'Hortalizas',
          retailUnit: 'lb',
          wholesaleUnit: 'Saco/50 lb',
          retailVariationPct: 1.0,
          wholesaleVariationPct: 0.5,
          retailMarketPrices: {
            'Mercado Nuevo': 55.00,
            'CONAPROPE': 50.00,
            'Los Mina': 50.00,
            'Villa Consuelo': 55.00,
            'MERCADOM': 40.00,
            'Supermercados': 58.67,
          },
          wholesaleMarketPrices: {
            'Mercado Nuevo': 1800.00,
          },
        ),
        MarketPriceVariant(
          id: 'ma-aji-02',
          code: 'MA-AJI-02',
          parentGroup: 'Ají',
          name: 'Ají (Morrón), primera',
          category: 'Hortalizas',
          retailUnit: 'lb',
          wholesaleUnit: 'Huacal/100 lb',
          retailVariationPct: 2.1,
          wholesaleVariationPct: 1.8,
          retailMarketPrices: {
            'Mercado Nuevo': 70.00,
            'CONAPROPE': 90.00,
            'Los Mina': 85.00,
            'Villa Consuelo': 100.00,
            'Cristo Rey': 80.00,
            'MERCADOM': 90.00,
            'Supermercados': 77.67,
          },
          wholesaleMarketPrices: {
            'Mercado Nuevo': 5500.00,
          },
        ),
      ],
    ),

    // --- FRUTAS ---
    MarketPriceGroup(
      id: 'aguacate',
      name: 'Aguacate',
      category: 'Frutas',
      imageUrl: 'https://images.unsplash.com/photo-1523049673857-eb18f1d7b578?w=200',
      iconKey: 'energy_savings_leaf',
      variants: [
        MarketPriceVariant(
          id: 'ma-agu-01',
          code: 'MA-AGU-01',
          parentGroup: 'Aguacate',
          name: 'Aguacate (Criollo), primera, mediano',
          category: 'Frutas',
          retailUnit: 'Unidad',
          wholesaleUnit: 'Ciento',
          retailVariationPct: 3.1,
          wholesaleVariationPct: 2.5,
          retailMarketPrices: {
            'Mercado Nuevo': 35.00,
            'CONAPROPE': 50.00,
            'Los Mina': 35.00,
            'Villa Consuelo': 35.00,
            'Cristo Rey': 50.00,
            'MERCADOM': 35.00,
          },
          wholesaleMarketPrices: {
            'Mercado Nuevo': 3000.00,
          },
        ),
        MarketPriceVariant(
          id: 'ma-agu-02',
          code: 'MA-AGU-02',
          parentGroup: 'Aguacate',
          name: 'Aguacate (Semíl-34), primera, mediano',
          category: 'Frutas',
          retailUnit: 'Unidad',
          wholesaleUnit: 'Ciento',
          retailVariationPct: 1.5,
          wholesaleVariationPct: 1.2,
          retailMarketPrices: {
            'Mercado Nuevo': 40.00,
            'CONAPROPE': 50.00,
            'Los Mina': 40.00,
          },
          wholesaleMarketPrices: {
            'Mercado Nuevo': 3000.00,
          },
        ),
      ],
    ),
    MarketPriceGroup(
      id: 'limon',
      name: 'Limón',
      category: 'Frutas',
      iconKey: 'energy_savings_leaf',
      variants: [
        MarketPriceVariant(
          id: 'ma-lim-01',
          code: 'MA-LIM-01',
          parentGroup: 'Limón',
          name: 'Limón (Persa), primera',
          category: 'Frutas',
          retailUnit: 'Doc',
          wholesaleUnit: 'Saco/600 Unidad',
          retailVariationPct: 0.9,
          wholesaleVariationPct: 0.4,
          retailMarketPrices: {
            'Mercado Nuevo': 108.00,
            'CONAPROPE': 180.00,
            'Los Mina': 144.00,
            'Villa Consuelo': 120.00,
            'Cristo Rey': 180.00,
            'MERCADOM': 120.00,
            'Supermercados': 128.00,
          },
          wholesaleMarketPrices: {
            'Mercado Nuevo': 4000.00,
          },
        ),
      ],
    ),
    MarketPriceGroup(
      id: 'pina',
      name: 'Piña',
      category: 'Frutas',
      iconKey: 'energy_savings_leaf',
      variants: [
        MarketPriceVariant(
          id: 'ma-pin-01',
          code: 'MA-PIN-01',
          parentGroup: 'Piña',
          name: 'Piña (MD2), grande, primera',
          category: 'Frutas',
          retailUnit: 'Unidad',
          wholesaleUnit: 'Ciento',
          retailVariationPct: 1.1,
          wholesaleVariationPct: 0.9,
          retailMarketPrices: {
            'Mercado Nuevo': 100.00,
            'CONAPROPE': 150.00,
            'Los Mina': 100.00,
            'Villa Consuelo': 120.00,
            'Cristo Rey': 130.00,
            'MERCADOM': 100.00,
            'Supermercados': 107.00,
          },
          wholesaleMarketPrices: {
            'Mercado Nuevo': 9000.00,
          },
        ),
      ],
    ),

    // --- PECUARIOS / AVÍCOLAS / LÁCTEOS ---
    MarketPriceGroup(
      id: 'pollo',
      name: 'Pollo',
      category: 'Pecuarios',
      iconKey: 'set_meal',
      variants: [
        MarketPriceVariant(
          id: 'ma-pol-01',
          code: 'MA-POL-01',
          parentGroup: 'Pollo',
          name: 'Pollo (Procesado), primera',
          category: 'Pecuarios',
          retailUnit: 'lb',
          wholesaleUnit: 'Quintal',
          retailVariationPct: 0.5,
          wholesaleVariationPct: 0.3,
          retailMarketPrices: {
            'Mercado Nuevo': 75.00,
            'CONAPROPE': 80.00,
            'Los Mina': 70.00,
            'Villa Consuelo': 80.00,
            'Cristo Rey': 73.00,
            'MERCADOM': 75.00,
            'Supermercados': 84.00,
          },
          wholesaleMarketPrices: {
            'Mercado Nuevo': 6800.00,
          },
        ),
      ],
    ),
    MarketPriceGroup(
      id: 'huevos',
      name: 'Huevos',
      category: 'Avícolas y Lácteos',
      iconKey: 'egg',
      variants: [
        MarketPriceVariant(
          id: 'ma-hue-01',
          code: 'MA-HUE-01',
          parentGroup: 'Huevos',
          name: 'Huevos (Consumo), primera, grande',
          category: 'Avícolas y Lácteos',
          retailUnit: 'Unidad',
          wholesaleUnit: 'Ciento',
          retailVariationPct: 0.0,
          wholesaleVariationPct: 0.0,
          retailMarketPrices: {
            'Mercado Nuevo': 8.00,
            'CONAPROPE': 7.00,
            'Los Mina': 8.00,
            'Villa Consuelo': 8.00,
            'Cristo Rey': 8.00,
            'MERCADOM': 7.00,
            'Supermercados': 9.83,
          },
          wholesaleMarketPrices: {
            'Mercado Nuevo': 650.00,
          },
        ),
      ],
    ),
    MarketPriceGroup(
      id: 'leche',
      name: 'Leche',
      category: 'Avícolas y Lácteos',
      iconKey: 'egg',
      variants: [
        MarketPriceVariant(
          id: 'ma-lec-01',
          code: 'MA-LEC-01',
          parentGroup: 'Leche',
          name: 'Leche (Líquida)',
          category: 'Avícolas y Lácteos',
          retailUnit: 'Litro',
          wholesaleUnit: 'Fardo/12 Ud',
          retailVariationPct: 0.4,
          wholesaleVariationPct: 0.2,
          retailMarketPrices: {
            'Mercado Nuevo': 85.00,
            'CONAPROPE': 80.00,
            'Los Mina': 85.00,
            'Villa Consuelo': 85.00,
            'Cristo Rey': 90.00,
            'MERCADOM': 90.00,
            'Supermercados': 78.00,
          },
          wholesaleMarketPrices: {
            'Mercado Nuevo': 930.00,
          },
        ),
      ],
    ),
  ];

  static const List<MarketNewsItem> _seedNews = [
    MarketNewsItem(
      id: 'dl-agro-001',
      title: 'Abastecimiento de arroz y habichuelas mantiene estabilidad en plazas del Gran Santo Domingo',
      summary:
          'Productores y comerciantes destacan un flujo regular en los molinos y mercados centrales, asegurando disponibilidad en las variedades Súper Selecto, Selecto y roja Yacomelo.',
      sourceName: 'Diario Libre',
      sourceSlug: 'diario_libre',
      sourceUrl: 'https://www.diariolibre.com/economia/agro',
      publishedAt: 'Hoy, 09:10 AM',
      category: 'Granos',
      relatedProducts: ['Arroz', 'Habichuela', 'Santo Domingo'],
      imageUrl: 'https://images.unsplash.com/photo-1586201375761-83865001e31c?w=600',
      readTimeMinutes: 3,
    ),
    MarketNewsItem(
      id: 'mercadom-002',
      title: 'MERCADOM amplía horario de recibo mayorista para productores de vegetales y musáceas',
      summary:
          'Mercados Dominicanos de Abasto Agropecuario informó mejoras logísticas para reducir pérdidas poscosecha en plátanos, tomates de invernadero y ajíes frescos.',
      sourceName: 'MERCADOM',
      sourceSlug: 'mercadom',
      sourceUrl: 'https://mercadom.gob.do/index.php/noticias',
      publishedAt: 'Hoy, 08:25 AM',
      category: 'Comercialización',
      relatedProducts: ['MERCADOM', 'Plátano', 'Tomate'],
      imageUrl: 'https://images.unsplash.com/photo-1592924357228-91a4daadcfea?w=600',
      readTimeMinutes: 3,
    ),
    MarketNewsItem(
      id: 'ntelemicro-003',
      title: 'Productores hortícolas reportan buena salida de papa Granola y cebolla criolla hacia la capital',
      summary:
          'Las zonas agrícolas de Constanza y San José de Ocoa incrementaron el despacho semanal hacia Mercado Nuevo y centros minoristas del Distrito Nacional.',
      sourceName: 'NTelemicro',
      sourceSlug: 'ntelemicro',
      sourceUrl: 'https://ntelemicro.com/tag/agricultura/',
      publishedAt: 'Ayer, 05:15 PM',
      category: 'Vegetales',
      relatedProducts: ['Papa', 'Cebolla', 'Vegetales'],
      imageUrl: 'https://images.unsplash.com/photo-1518977676601-b53f82aba655?w=600',
      readTimeMinutes: 4,
    ),
    MarketNewsItem(
      id: 'eldinero-004',
      title: 'Exportaciones de aguacate y piña MD2 impulsan ingresos del sector frutícola dominicano',
      summary:
          'El dinamismo de la demanda externa en Norteamérica y Europa consolida contratos directos con asociaciones de productores certificados.',
      sourceName: 'elDinero',
      sourceSlug: 'eldinero',
      sourceUrl: 'https://eldinero.com.do/agricultura/',
      publishedAt: 'Ayer, 11:40 AM',
      category: 'Frutas',
      relatedProducts: ['Aguacate', 'Piña MD2', 'Exportación'],
      imageUrl: 'https://images.unsplash.com/photo-1523049673857-eb18f1d7b578?w=600',
      readTimeMinutes: 3,
    ),
    MarketNewsItem(
      id: 'elnacional-005',
      title: 'Sector avícola y ganadero evalúa comportamiento de costos en pollo procesado, huevos y leche',
      summary:
          'Representantes agropecuarios destacan el equilibrio entre oferta en granjas nacionales y precios al consumidor en mercados populares.',
      sourceName: 'El Nacional',
      sourceSlug: 'elnacional',
      sourceUrl: 'https://elnacional.com.do/temas/agricultura/',
      publishedAt: '25 nov. 2026',
      category: 'Pecuarios',
      relatedProducts: ['Pollo', 'Huevos', 'Leche'],
      imageUrl: 'https://images.unsplash.com/photo-1536511135899-7f551817e089?w=600',
      readTimeMinutes: 3,
    ),
  ];

  @override
  MarketPriceSnapshot getSeedPrices() {
    return const MarketPriceSnapshot(
      meta: _seedMeta,
      groups: _seedGroups,
    );
  }

  @override
  List<MarketNewsItem> getSeedNews() {
    return List.unmodifiable(_seedNews);
  }

  @override
  Future<MarketPriceSnapshot> fetchLatestPrices() async {
    return getSeedPrices();
  }

  @override
  Future<List<MarketPriceHistoryPoint>> fetchPriceHistory({
    required String productCode,
    required bool isWholesale,
  }) async {
    return const [];
  }

  @override
  Future<List<MarketNewsItem>> fetchLatestNews({
    String? category,
    int limit = 30,
  }) async {
    final seed = getSeedNews();
    if (category == null || category == 'Todas') {
      return seed.take(limit).toList();
    }
    return seed
        .where((n) => n.category.toLowerCase() == category.toLowerCase())
        .take(limit)
        .toList();
  }
}

/// Repositorio conectado a PostgREST (PostgreSQL en Hostinger VPS).
/// Utiliza proyección vertical estricta (?select=) y respaldo automático offline.
class PostgrestMarketDataRepository implements IMarketDataRepository {
  final String baseUrl;
  final http.Client _client;
  final SeedMarketDataRepository _fallback;

  PostgrestMarketDataRepository({
    String? baseUrl,
    http.Client? client,
    SeedMarketDataRepository fallback = const SeedMarketDataRepository(),
  }) : baseUrl = (baseUrl ??
                const String.fromEnvironment(
                  'POSTGREST_BASE_URL',
                  defaultValue: '',
                ))
            .trim()
            .replaceAll(RegExp(r'/+$'), ''),
       _client = client ?? http.Client(),
       _fallback = fallback;

  bool get isConfigured => baseUrl.isNotEmpty;

  @override
  MarketPriceSnapshot getSeedPrices() => _fallback.getSeedPrices();

  @override
  List<MarketNewsItem> getSeedNews() => _fallback.getSeedNews();

  @override
  Future<MarketPriceSnapshot> fetchLatestPrices() async {
    if (!isConfigured) {
      return _fallback.getSeedPrices();
    }

    try {
      final uri = Uri.parse(
        '$baseUrl/mv_latest_market_prices'
        '?select=product_id,code,parent_group,canonical_name,category,'
        'image_url,market_channel,unit_label,avg_price_rd,min_price_rd,'
        'max_price_rd,prev_avg_price_rd,variation_pct,markets_json,'
        'report_date,usd_exchange_rate'
        '&order=category.asc,parent_group.asc,canonical_name.asc',
      );
      final response = await _client
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 12));

      if (response.statusCode != 200) {
        return _fallback.getSeedPrices();
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! List || decoded.isEmpty) {
        return _fallback.getSeedPrices();
      }

      return _parseMaterializedRows(decoded);
    } catch (_) {
      return _fallback.getSeedPrices();
    }
  }

  MarketPriceSnapshot _parseMaterializedRows(List<dynamic> rows) {
    String reportDate = '2026-11-25';
    double usdRate = 60.53;

    final Map<String, Map<String, dynamic>> variantAcc = {};

    for (final raw in rows) {
      if (raw is! Map<String, dynamic>) continue;
      reportDate = raw['report_date']?.toString() ?? reportDate;
      usdRate = (raw['usd_exchange_rate'] as num?)?.toDouble() ?? usdRate;

      final code = raw['code']?.toString() ?? '';
      if (code.isEmpty) continue;

      final acc = variantAcc.putIfAbsent(code, () {
        return {
          'id': raw['product_id']?.toString() ?? code,
          'code': code,
          'parentGroup': raw['parent_group']?.toString() ?? 'Otros',
          'name': raw['canonical_name']?.toString() ?? code,
          'category': raw['category']?.toString() ?? 'Otros',
          'imageUrl': raw['image_url']?.toString(),
          'retailUnit': 'lb',
          'wholesaleUnit': 'Quintal',
          'retailAvg': null as double?,
          'wholesaleAvg': null as double?,
          'retailVar': 0.0,
          'wholesaleVar': 0.0,
          'retailMarkets': <String, double?>{},
          'wholesaleMarkets': <String, double?>{},
        };
      });

      final channel = raw['market_channel']?.toString();
      final unitLabel = raw['unit_label']?.toString() ?? 'lb';
      final avgRd = (raw['avg_price_rd'] as num?)?.toDouble();
      final varPct = (raw['variation_pct'] as num?)?.toDouble() ?? 0.0;
      final marketsJson = raw['markets_json'] as Map<String, dynamic>? ?? {};
      final parsedMarkets = <String, double?>{};
      marketsJson.forEach((k, v) {
        final numVal = (v as num?)?.toDouble();
        parsedMarkets[k] = (numVal != null && numVal > 0) ? numVal : null;
      });

      if (channel == 'retail') {
        acc['retailUnit'] = unitLabel;
        acc['retailAvg'] = avgRd;
        acc['retailVar'] = varPct;
        acc['retailMarkets'] = parsedMarkets;
      } else if (channel == 'wholesale') {
        acc['wholesaleUnit'] = unitLabel;
        acc['wholesaleAvg'] = avgRd;
        acc['wholesaleVar'] = varPct;
        acc['wholesaleMarkets'] = parsedMarkets;
      }
    }

    final Map<String, List<MarketPriceVariant>> byGroup = {};
    final Map<String, String> groupCategory = {};
    final Map<String, String?> groupImage = {};

    for (final entry in variantAcc.values) {
      final parentGroup = entry['parentGroup'] as String;
      groupCategory[parentGroup] = entry['category'] as String;
      groupImage.putIfAbsent(parentGroup, () => entry['imageUrl'] as String?);

      final variant = MarketPriceVariant(
        id: entry['id'] as String,
        code: entry['code'] as String,
        parentGroup: parentGroup,
        name: entry['name'] as String,
        category: entry['category'] as String,
        retailUnit: entry['retailUnit'] as String,
        wholesaleUnit: entry['wholesaleUnit'] as String,
        retailAvgPrice: entry['retailAvg'] as double?,
        wholesaleAvgPrice: entry['wholesaleAvg'] as double?,
        retailVariationPct: entry['retailVar'] as double,
        wholesaleVariationPct: entry['wholesaleVar'] as double,
        retailMarketPrices: entry['retailMarkets'] as Map<String, double?>,
        wholesaleMarketPrices:
            entry['wholesaleMarkets'] as Map<String, double?>,
      );
      byGroup.putIfAbsent(parentGroup, () => []).add(variant);
    }

    final groups = byGroup.entries.map((e) {
      final slug = e.key.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-');
      return MarketPriceGroup(
        id: slug,
        name: e.key,
        category: groupCategory[e.key] ?? 'Otros',
        imageUrl: groupImage[e.key],
        iconKey: _iconKeyForCategory(groupCategory[e.key] ?? ''),
        variants: e.value,
      );
    }).toList();

    return MarketPriceSnapshot(
      meta: MarketPriceReportMeta(
        reportDate: reportDate,
        usdExchangeRate: usdRate,
        sourceName: 'Ministerio de Agricultura RD',
        isRemote: true,
      ),
      groups: groups,
    );
  }

  static String _iconKeyForCategory(String category) {
    final c = category.toLowerCase();
    if (c.contains('cereal')) return 'grain';
    if (c.contains('legum')) return 'grass';
    if (c.contains('raíc') || c.contains('tub')) return 'nature';
    if (c.contains('musá')) return 'spa';
    if (c.contains('hortal')) return 'local_florist';
    if (c.contains('frut')) return 'energy_savings_leaf';
    if (c.contains('pecuar')) return 'set_meal';
    if (c.contains('avícol') || c.contains('láct')) return 'egg';
    return 'eco';
  }

  @override
  Future<List<MarketPriceHistoryPoint>> fetchPriceHistory({
    required String productCode,
    required bool isWholesale,
  }) async {
    if (!isConfigured || productCode.isEmpty) {
      return const [];
    }
    try {
      final channel = isWholesale ? 'wholesale' : 'retail';
      final uri = Uri.parse(
        '$baseUrl/v_market_price_history'
        '?select=report_date,avg_price_rd,markets_json'
        '&code=eq.${Uri.encodeComponent(productCode)}'
        '&market_channel=eq.$channel'
        '&order=report_date.asc&limit=30',
      );
      final response = await _client
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return const [];
      final decoded = jsonDecode(response.body);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(MarketPriceHistoryPoint.fromJson)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<List<MarketNewsItem>> fetchLatestNews({
    String? category,
    int limit = 30,
  }) async {
    if (!isConfigured) {
      return _fallback.fetchLatestNews(category: category, limit: limit);
    }

    try {
      final categoryFilter = (category != null && category != 'Todas')
          ? '&category=eq.${Uri.encodeComponent(category)}'
          : '';
      final uri = Uri.parse(
        '$baseUrl/market_news'
        '?select=id,source_slug,source_name,source_url,title,summary,'
        'category,related_products,image_url,read_time_minutes,published_at'
        '$categoryFilter'
        '&order=published_at.desc&limit=$limit',
      );
      final response = await _client
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) {
        return _fallback.fetchLatestNews(category: category, limit: limit);
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! List || decoded.isEmpty) {
        return _fallback.fetchLatestNews(category: category, limit: limit);
      }
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(MarketNewsItem.fromJson)
          .toList();
    } catch (_) {
      return _fallback.fetchLatestNews(category: category, limit: limit);
    }
  }
}
