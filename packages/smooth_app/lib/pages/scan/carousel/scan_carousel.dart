import 'dart:async';

import 'package:carousel_slider/carousel_slider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:scanner_shared/scanner_shared.dart';
import 'package:smooth_app/cards/product_cards/smooth_product_card_error.dart';
import 'package:smooth_app/cards/product_cards/smooth_product_card_loading.dart';
import 'package:smooth_app/cards/product_cards/smooth_product_card_not_found.dart';
import 'package:smooth_app/data_models/continuous_scan_model.dart';
import 'package:smooth_app/generic_lib/design_constants.dart';
import 'package:smooth_app/pages/scan/carousel/main_card/scan_main_card.dart';
import 'package:smooth_app/pages/scan/carousel/scan_carousel_manager.dart';
import 'package:smooth_app/pages/scan/scan_product_card_loader.dart';

class ScanPageCarousel extends StatefulWidget {
  const ScanPageCarousel({this.onPageChangedTo});

  final Function(int page, String? productBarcode)? onPageChangedTo;

  @override
  State<ScanPageCarousel> createState() => _ScanPageCarouselState();
}

class _ScanPageCarouselState extends State<ScanPageCarousel> {
  static const double HORIZONTAL_SPACE_BETWEEN_CARDS = 5.0;

  List<String> barcodes = <String>[];
  String? _lastConsultedBarcode;
  int? _pendingMovePage;
  bool _moveCallbackScheduled = false;
  bool _isFlushingMove = false;
  int _lastIndex = 0;

  late ContinuousScanModel _model;

  void _syncCarouselWithModel() {
    _model = Provider.of<ContinuousScanModel>(context, listen: false);
    final (String, String?) _ = context
        .select<ContinuousScanModel, (String, String?)>(
          (ContinuousScanModel model) => (
            model.getBarcodes().join('\u0000'),
            model.latestConsultedBarcode,
          ),
        );

    barcodes = List<String>.of(_model.getBarcodes());
    final String? latestConsultedBarcode = _model.latestConsultedBarcode;

    if (barcodes.isEmpty) {
      // Ensure to reset all variables
      _lastConsultedBarcode = null;
      _pendingMovePage = null;
      _lastIndex = 0;
      return;
    } else if (_lastConsultedBarcode == latestConsultedBarcode) {
      // Prevent multiple irrelevant movements
      return;
    }

    _lastConsultedBarcode = latestConsultedBarcode;
    final int cardsCount = barcodes.length + 1;

    if (latestConsultedBarcode != null && latestConsultedBarcode.isNotEmpty) {
      final int indexBarcode = barcodes.indexOf(latestConsultedBarcode);
      if (indexBarcode >= 0) {
        final int indexCarousel = indexBarcode + 1;
        _scheduleMoveControllerTo(indexCarousel);
      } else {
        if (_lastIndex >= cardsCount) {
          _scheduleMoveControllerTo(cardsCount - 1);
        } else {
          _scheduleMoveControllerTo(_lastIndex);
        }
      }
    } else {
      _scheduleMoveControllerTo(0);
    }
  }

  void _scheduleMoveControllerTo(int page) {
    _pendingMovePage = page;
    if (_moveCallbackScheduled) {
      return;
    }
    _moveCallbackScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _moveCallbackScheduled = false;
      unawaited(_flushPendingMove());
    });
  }

  Future<void> _flushPendingMove() async {
    if (!mounted || _isFlushingMove) {
      return;
    }
    _isFlushingMove = true;
    try {
      final ExternalScanCarouselManagerState manager =
          ExternalScanCarouselManager.read(context);
      while (mounted) {
        final int? targetPage = _pendingMovePage;
        if (targetPage == null) {
          return;
        }
        _pendingMovePage = null;
        if (!manager.controller.ready) {
          await manager.controller.onReady;
          if (!mounted) {
            return;
          }
          // If a newer target arrived while waiting for the controller, handle it.
          if (_pendingMovePage != null) {
            continue;
          }
        }
        await _moveControllerTo(targetPage, manager);
      }
    } finally {
      _isFlushingMove = false;
    }
  }

  Future<void> _moveControllerTo(
    int page,
    ExternalScanCarouselManagerState manager,
  ) async {
    if (_lastIndex != page) {
      widget.onPageChangedTo?.call(
        page,
        page >= 1 && page <= barcodes.length ? barcodes[page - 1] : null,
      );
      await manager.animatePageTo(page);
    }
  }

  @override
  Widget build(BuildContext context) {
    _syncCarouselWithModel();

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        return CarouselSlider.builder(
          itemCount: barcodes.length + 1,
          itemBuilder:
              (BuildContext context, int itemIndex, int itemRealIndex) {
                return SizedBox.expand(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: HORIZONTAL_SPACE_BETWEEN_CARDS,
                    ),
                    child: itemIndex == 0
                        ? const ScanMainCard()
                        : _getWidget(itemIndex - 1),
                  ),
                );
              },
          carouselController: ExternalScanCarouselManager.watch(
            context,
          ).controller,
          options: CarouselOptions(
            enlargeCenterPage: false,
            viewportFraction: _computeViewPortFraction(),
            height: constraints.maxHeight,
            enableInfiniteScroll: false,
            onPageChanged: (int index, CarouselPageChangedReason reason) {
              _lastIndex = index;

              if (index > 0) {
                if (reason == CarouselPageChangedReason.manual) {
                  _model.lastConsultedBarcode = barcodes[index - 1];
                  _lastConsultedBarcode = _model.latestConsultedBarcode;
                }
              } else if (index == 0) {
                _model.lastConsultedBarcode = null;
                _lastConsultedBarcode = null;
              }
            },
          ),
        );
      },
    );
  }

  /// Displays the card for this [index] of a list of [barcodes]
  ///
  /// There are special cases when the item display is refreshed
  /// after the product disappeared and before the whole carousel is refreshed.
  /// In those cases, we don't want the app to crash and display a Container
  /// instead in the meanwhile.
  Widget _getWidget(int index) {
    if (index >= barcodes.length) {
      return EMPTY_WIDGET;
    }

    final String barcode = barcodes[index];

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        return Provider<ScanCardDensity>.value(
          value: ScanCardDensity.getDensity(context, constraints),
          child: _cardWidget(barcode),
        );
      },
    );
  }

  Widget _cardWidget(String barcode) =>
      Selector<ContinuousScanModel, ScannedProductState?>(
        selector: (_, ContinuousScanModel model) =>
            model.getBarcodeState(barcode),
        builder: (_, ScannedProductState? state, _) {
          switch (state) {
            case null:
              return EMPTY_WIDGET;
            case ScannedProductState.FOUND:
            case ScannedProductState.CACHED:
              return ScanProductCardLoader(
                barcode: barcode,
                onRemoveProduct: (_) => _model.removeBarcode(barcode),
              );
            case ScannedProductState.LOADING:
              return ScanProductCardLoading(
                barcode: barcode,
                onRemoveProduct: (_) => _model.removeBarcode(barcode),
              );
            case ScannedProductState.NOT_FOUND:
            case ScannedProductState.FOUND_BUT_CONSIDERED_AS_NOT_FOUND:
              return ScanProductCardNotFound(
                barcode: barcode,
                onAddProduct: () async {
                  await _model.refresh();
                  if (mounted) {
                    setState(() {});
                  }
                },
                onRemoveProduct: (_) => _model.removeBarcode(barcode),
              );
            case ScannedProductState.ERROR_INTERNET:
              return ScanProductCardError(
                barcode: barcode,
                errorType: ScannedProductState.ERROR_INTERNET,
                onRemoveProduct: (_) => _model.removeBarcode(barcode),
              );
          }
        },
      );

  double _computeViewPortFraction() {
    final double screenWidth = MediaQuery.sizeOf(context).width;
    if (barcodes.isEmpty) {
      return 0.95;
    }

    return (screenWidth -
            (SmoothBarcodeScannerVisor.CORNER_PADDING * 2) -
            (SmoothBarcodeScannerVisor.STROKE_WIDTH * 2) +
            (HORIZONTAL_SPACE_BETWEEN_CARDS * 4)) /
        screenWidth;
  }
}

enum ScanCardDensity {
  DENSE,
  NORMAL;

  static ScanCardDensity getDensity(
    BuildContext context,
    BoxConstraints constraints,
  ) {
    final bool dense =
        constraints.maxHeight <= 400.0 ||
        MediaQuery.textScalerOf(context).scale(1.0) >= 1.30;
    return dense ? ScanCardDensity.DENSE : ScanCardDensity.NORMAL;
  }
}
