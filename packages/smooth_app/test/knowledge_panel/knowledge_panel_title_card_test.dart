import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:openfoodfacts/openfoodfacts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smooth_app/cards/category_cards/svg_cache.dart';
import 'package:smooth_app/data_models/preferences/user_preferences.dart';
import 'package:smooth_app/data_models/product_preferences.dart';
import 'package:smooth_app/data_models/user_management_provider.dart';
import 'package:smooth_app/knowledge_panel/knowledge_panels/knowledge_panel_title_card.dart';
import 'package:smooth_app/themes/color_provider.dart';
import 'package:smooth_app/themes/contrast_provider.dart';
import 'package:smooth_app/themes/theme_provider.dart';

import '../tests_utils/mocks.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'KnowledgePanelTitleCard renders icon at 36.0 without CircleAvatar by default',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(mockSharedPreferences());
      final UserPreferences userPreferences =
          await UserPreferences.getUserPreferences();
      final ProductPreferences productPreferences = ProductPreferences(
        ProductPreferencesSelection(
          setImportance: userPreferences.setImportance,
          getImportance: userPreferences.getImportance,
          notify: () {},
        ),
      );

      await tester.pumpWidget(
        MockSmoothApp(
          userPreferences,
          UserManagementProvider(),
          productPreferences,
          ThemeProvider(userPreferences),
          TextContrastProvider(userPreferences),
          ColorProvider(userPreferences),
          const Scaffold(
            body: KnowledgePanelTitleCard(
              knowledgePanelTitleElement: TitleElement(
                title: 'Processed foods',
                iconUrl: 'https://static.openfoodfacts.org/images/icons/dist/nova-group-3.svg',
              ),
              isClickable: true,
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(CircleAvatar), findsNothing);
      final SvgCache icon = tester.widget<SvgCache>(find.byType(SvgCache));
      expect(icon.width, 36.0);
      expect(icon.height, 36.0);
    },
  );
}
