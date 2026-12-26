import 'package:flutter/material.dart';
import '../theme/ktm_theme.dart';

class KtmSegmentedTab extends StatelessWidget {
  final List<String> tabs;
  final int selectedIndex;
  final ValueChanged<int> onTabChanged;
  final double height;
  final double minTabWidth;

  const KtmSegmentedTab({
    super.key,
    required this.tabs,
    required this.selectedIndex,
    required this.onTabChanged,
    this.height = 48.0,
    this.minTabWidth = 108.0,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final textScaler = MediaQuery.of(context).textScaler;
        final double scaledMinTabWidth = textScaler.scale(minTabWidth);
        // Container has 4px padding on each side (8px total)
        final double availableWidth = constraints.maxWidth - 8.0;
        final double totalRequiredWidth = tabs.length * scaledMinTabWidth;
        final bool shouldScroll = availableWidth < totalRequiredWidth;

        Widget buildTabItem(int index, {double? fixedWidth}) {
          final isSelected = selectedIndex == index;
          final tabWidget = GestureDetector(
            onTap: () => onTabChanged(index),
            behavior: HitTestBehavior.opaque,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeInOut,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: isSelected ? KtmTheme.orange : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
                boxShadow: isSelected
                    ? [
                        const BoxShadow(
                          color: Color(0x66FF6600),
                          blurRadius: 8,
                          offset: Offset(0, 2),
                        ),
                      ]
                    : null,
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.center,
                child: Text(
                  tabs[index],
                  maxLines: 1,
                  softWrap: false,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: isSelected ? FontWeight.w900 : FontWeight.w600,
                    color: isSelected ? Colors.white : Colors.white60,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
            ),
          );

          if (fixedWidth != null) {
            return SizedBox(
              width: fixedWidth,
              height: double.infinity,
              child: tabWidget,
            );
          }

          return Expanded(
            child: SizedBox(
              height: double.infinity,
              child: tabWidget,
            ),
          );
        }

        if (shouldScroll) {
          return Container(
            height: height,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: const Color(0xFF141416),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: KtmTheme.border),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(tabs.length, (index) {
                  return Padding(
                    padding: EdgeInsets.only(right: index < tabs.length - 1 ? 4.0 : 0.0),
                    child: buildTabItem(index, fixedWidth: scaledMinTabWidth),
                  );
                }),
              ),
            ),
          );
        }

        return Container(
          height: height,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: const Color(0xFF141416),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: KtmTheme.border),
          ),
          child: Row(
            children: List.generate(tabs.length, (index) => buildTabItem(index)),
          ),
        );
      },
    );
  }
}
