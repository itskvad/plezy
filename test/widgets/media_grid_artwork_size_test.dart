import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/media/media_backend.dart';
import 'package:plezy/media/media_item.dart';
import 'package:plezy/media/media_kind.dart';
import 'package:plezy/services/settings_service.dart';
import 'package:plezy/theme/mono_theme.dart';
import 'package:plezy/utils/media_image_helper.dart';
import 'package:plezy/utils/layout_constants.dart';
import 'package:plezy/widgets/media_card.dart';
import 'package:plezy/widgets/media_grid_delegate.dart';
import 'package:plezy/widgets/optimized_media_image.dart';

import '../test_helpers/prefs.dart';

void main() {
  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  testWidgets('prefetch dimensions match the rendered grid poster', (tester) async {
    final item = MediaItem(id: 'movie_1', backend: MediaBackend.plex, kind: MediaKind.movie, title: 'Movie');
    late Size artworkSize;
    late double cellHeight;
    await tester.pumpWidget(
      MaterialApp(
        theme: monoTheme(MonoPalette.dark),
        home: Scaffold(
          body: Builder(
            builder: (context) {
              artworkSize = MediaGridDelegate.artworkSizeFor(itemWidth: 202);
              cellHeight = MediaGridDelegate.cellHeightFor(context: context, itemWidth: 202);
              return Center(
                child: SizedBox(
                  width: 202,
                  height: cellHeight,
                  child: MediaCard(item: item, viewModeOverride: ViewMode.grid, isOffline: true),
                ),
              );
            },
          ),
        ),
      ),
    );
    final image = find.byType(OptimizedMediaImage);
    expect(image, findsOneWidget);
    final renderedSize = tester.getSize(image);
    expect(renderedSize.width, closeTo(artworkSize.width, 0.01));
    expect(renderedSize.height, closeTo(artworkSize.height, 0.01));
    final context = tester.element(image);
    final ratio = MediaImageHelper.artworkPixelRatio(context);
    (int, int) decodeSize(Size size) => MediaImageHelper.getMemCacheDimensions(
      displayWidth: (size.width * ratio).round(),
      displayHeight: (size.height * ratio).round(),
    );
    expect(decodeSize(renderedSize), decodeSize(artworkSize));
  });

  test('captioned grid artwork excludes card padding and captions', () {
    final size = MediaGridDelegate.artworkSizeFor(itemWidth: 202);
    final width = 202 - MediaCard.gridCardPadding.horizontal;
    expect(size.width, width);
    expect(size.height, width / GridLayoutConstants.posterAspectRatio);
  });

  test('full bleed and square artwork use the requested shape', () {
    final full = MediaGridDelegate.artworkSizeFor(itemWidth: 202, fullBleedImage: true);
    expect(full.width, 202);
    expect(full.height, 202 / GridLayoutConstants.posterAspectRatio);
    final square = MediaGridDelegate.artworkSizeFor(itemWidth: 202, shape: CardShape.square);
    expect(square.height, square.width / GridLayoutConstants.squareAspectRatio);
  });
}
