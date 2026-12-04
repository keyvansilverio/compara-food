// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../theme.dart';

/// Efeito shimmer leve sem dependências externas, respeitando redução de movimento do SO.
class ShimmerContainer extends StatefulWidget {
  const ShimmerContainer({super.key, required this.child});

  final Widget child;

  @override
  State<ShimmerContainer> createState() => _ShimmerContainerState();
}

class _ShimmerContainerState extends State<ShimmerContainer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1300),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduceMotion) return widget.child;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final slide = -1.0 + (_controller.value * 3.0);
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) {
            return LinearGradient(
              begin: Alignment(slide - 1.0, 0),
              end: Alignment(slide, 0),
              colors: const [
                Color(0xFFE5E7EB),
                Color(0xFFF3F4F6),
                Color(0xFFE5E7EB),
              ],
            ).createShader(bounds);
          },
          child: child,
        );
      },
      child: widget.child,
    );
  }
}

class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.borderRadius = 10,
  });

  final double? width;
  final double height;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xFFE5E7EB),
        borderRadius: BorderRadius.circular(borderRadius),
      ),
    );
  }
}

class SearchLoadingSkeleton extends StatelessWidget {
  const SearchLoadingSkeleton({super.key, this.itemCount = 3});

  final int itemCount;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Carregando restaurantes e preços comparados',
      child: ShimmerContainer(
        child: Column(
          children: List.generate(
            itemCount,
            (_) => Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.border),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonBox(width: 86, height: 86, borderRadius: 14),
                      SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SkeletonBox(width: 170, height: 18, borderRadius: 6),
                            SizedBox(height: 8),
                            Row(
                              children: [
                                SkeletonBox(width: 48, height: 22, borderRadius: 8),
                                SizedBox(width: 8),
                                Expanded(child: SkeletonBox(height: 14, borderRadius: 6)),
                              ],
                            ),
                            SizedBox(height: 8),
                            SkeletonBox(width: 140, height: 12, borderRadius: 6),
                          ],
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(child: SkeletonBox(height: 58, borderRadius: 10)),
                      SizedBox(width: 6),
                      Expanded(child: SkeletonBox(height: 58, borderRadius: 10)),
                      SizedBox(width: 6),
                      Expanded(child: SkeletonBox(height: 58, borderRadius: 10)),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class RestaurantDetailSkeleton extends StatelessWidget {
  const RestaurantDetailSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Carregando cardápio comparado do restaurante',
      child: ShimmerContainer(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.border),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: SkeletonBox(height: 22, borderRadius: 6)),
                      SizedBox(width: 12),
                      SkeletonBox(width: 56, height: 26, borderRadius: 8),
                    ],
                  ),
                  SizedBox(height: 10),
                  SkeletonBox(width: 210, height: 14, borderRadius: 6),
                  SizedBox(height: 14),
                  SkeletonBox(width: 150, height: 12, borderRadius: 6),
                ],
              ),
            ),
            const SizedBox(height: 12),
            const SkeletonBox(height: 48, borderRadius: 14),
            const SizedBox(height: 14),
            ...List.generate(
              3,
              (_) => Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: const Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SkeletonBox(width: 150, height: 16, borderRadius: 6),
                          SizedBox(height: 8),
                          SkeletonBox(height: 12, borderRadius: 6),
                          SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(child: SkeletonBox(height: 36, borderRadius: 8)),
                              SizedBox(width: 6),
                              Expanded(child: SkeletonBox(height: 36, borderRadius: 8)),
                              SizedBox(width: 6),
                              Expanded(child: SkeletonBox(height: 36, borderRadius: 8)),
                            ],
                          ),
                        ],
                      ),
                    ),
                    SizedBox(width: 10),
                    SkeletonBox(width: 104, height: 96, borderRadius: 14),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class CartComparisonSkeleton extends StatelessWidget {
  const CartComparisonSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Calculando comparação completa do carrinho',
      child: ShimmerContainer(
        child: Column(
          children: [
            const SkeletonBox(height: 52, borderRadius: 14),
            const SizedBox(height: 14),
            ...List.generate(
              3,
              (_) => Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.border),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        SkeletonBox(width: 90, height: 22, borderRadius: 6),
                        SkeletonBox(width: 84, height: 22, borderRadius: 6),
                      ],
                    ),
                    SizedBox(height: 10),
                    SkeletonBox(width: 200, height: 14, borderRadius: 6),
                    SizedBox(height: 14),
                    Row(
                      children: [
                        SkeletonBox(width: 88, height: 36, borderRadius: 10),
                        SizedBox(width: 10),
                        Expanded(child: SkeletonBox(height: 44, borderRadius: 12)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class EngagementLoadingSkeleton extends StatelessWidget {
  const EngagementLoadingSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Carregando favoritos, histórico e alertas',
      child: ShimmerContainer(
        child: ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: 5,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (_, __) => Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: const Row(
              children: [
                SkeletonBox(width: 36, height: 36, borderRadius: 18),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonBox(width: 160, height: 15, borderRadius: 6),
                      SizedBox(height: 6),
                      SkeletonBox(width: 110, height: 12, borderRadius: 6),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
