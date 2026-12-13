import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:app_mercadito/theme/app_theme.dart';

void main() {
  group('Local Bundled Fonts (Offline) Tests', () {
    setUp(() {
      GoogleFonts.config.allowRuntimeFetching = false;
    });

    testWidgets(
      'All app GoogleFonts families and weights load from local assets/fonts without network fetching',
      (WidgetTester tester) async {
        await tester.runAsync(() async {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              darkTheme: AppTheme.darkTheme,
              home: Scaffold(
                body: Column(
                  children: [
                    Text('Jakarta 400', style: GoogleFonts.plusJakartaSans()),
                    Text('Jakarta 500', style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w500)),
                    Text('Jakarta 600', style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w600)),
                    Text('Jakarta 700', style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700)),
                    Text('Jakarta 800', style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w800)),
                    Text('Jakarta Italic', style: GoogleFonts.plusJakartaSans(fontStyle: FontStyle.italic)),
                    Text('Manrope 600', style: GoogleFonts.manrope(fontWeight: FontWeight.w600)),
                    Text('Manrope 700', style: GoogleFonts.manrope(fontWeight: FontWeight.w700)),
                    Text('Manrope 800', style: GoogleFonts.manrope(fontWeight: FontWeight.w800)),
                    Text('Inter 400', style: GoogleFonts.inter(fontWeight: FontWeight.w400)),
                    Text('Inter 600', style: GoogleFonts.inter(fontWeight: FontWeight.w600)),
                    Text('Inter 700', style: GoogleFonts.inter(fontWeight: FontWeight.w700)),
                    Text('Inter 900', style: GoogleFonts.inter(fontWeight: FontWeight.w900)),
                    Text('Poppins 900', style: GoogleFonts.poppins(fontWeight: FontWeight.w900)),
                    Text('JetBrains 500', style: GoogleFonts.jetBrainsMono(fontWeight: FontWeight.w500)),
                    Text('JetBrains 700', style: GoogleFonts.jetBrainsMono(fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
            ),
          );
          await GoogleFonts.pendingFonts();
        });
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Jakarta 400'), findsOneWidget);
        expect(find.text('Manrope 800'), findsOneWidget);
        expect(find.text('Inter 900'), findsOneWidget);
        expect(find.text('Poppins 900'), findsOneWidget);
        expect(find.text('JetBrains 700'), findsOneWidget);
      },
    );

    test('AppTheme caches lightTheme and darkTheme instances', () {
      expect(identical(AppTheme.lightTheme, AppTheme.lightTheme), isTrue);
      expect(identical(AppTheme.darkTheme, AppTheme.darkTheme), isTrue);
    });
  });
}
