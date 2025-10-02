import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/widget_previews.dart';
import 'package:motor/motor.dart';
import 'package:oref/oref.dart';

void main() {
  runApp(const MainApp());
}

class MainApp extends StatelessWidget {
  const MainApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      home: HomeView(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class HomeView extends StatelessWidget {
  const HomeView({super.key});

  @override
  Widget build(BuildContext context) {
    final scrollMetric = signal<ScrollMetrics?>(context, null);
    final top = signal<double>(context, 0);

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Stack(
            fit: StackFit.expand,
            children: [
              BallView(
                scrollMetric: scrollMetric,
                onPhaseChanged: (value) {
                  if (value case PhaseSettled(
                    phase: BallPhase.bouncingDown || BallPhase.bouncingUp,
                  )) {
                    top(120);
                  }
                  if (value case PhaseTransitioning(to: BallPhase.release)) {
                    top(0);
                  }
                },
              ),

              Positioned.fill(
                child: SingleMotionBuilder(
                  motion: Motion.cupertino(),
                  value: watch(context, top.call),
                  builder: (context, value, child) =>
                      NotificationListener<ScrollNotification>(
                        onNotification: (value) {
                          if (value case UserScrollNotification()) {
                            scrollMetric(value.metrics.copyWith(pixels: 0));
                          } else {
                            scrollMetric(value.metrics);
                          }
                          return false;
                        },
                        child: GridView.builder(
                          padding: EdgeInsets.only(top: value),
                          physics: const BouncingScrollPhysics(
                            parent: AlwaysScrollableScrollPhysics(),
                          ),
                          gridDelegate:
                              const SliverGridDelegateWithMaxCrossAxisExtent(
                                maxCrossAxisExtent: 200,
                              ),
                          itemCount: 10,
                          itemBuilder: (context, index) {
                            return Card(
                              clipBehavior: Clip.hardEdge,
                              child: Column(
                                children: [
                                  Expanded(
                                    child: ColoredBox(
                                      color:
                                          Colors.primaries[index %
                                              Colors.primaries.length],
                                      child: Center(),
                                    ),
                                  ),
                                  Padding(
                                    padding: EdgeInsets.all(8),
                                    child: Text('Basketball ticket'),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class BallView extends StatefulWidget {
  const BallView({
    super.key,
    required this.scrollMetric,
    required this.onPhaseChanged,
  });

  final Signal<ScrollMetrics?> scrollMetric;
  final ValueChanged<PhaseTransition<BallPhase>> onPhaseChanged;

  @override
  State<BallView> createState() => _BallViewState();
}

enum BallPhase {
  idle,
  pending,
  bouncingDown,
  bouncingUp,
  loaded,
  release,
  completed,
}

class BallState {
  const BallState({
    required this.translateX,
    required this.alignment,
    this.shadowAlignment,
    required this.rotation,
  });

  final double translateX;
  final Alignment alignment;
  final Alignment? shadowAlignment;
  final double rotation;
}

class BallStateConverter extends MotionConverter<BallState> {
  const BallStateConverter();

  @override
  BallState denormalize(List<double> values) => BallState(
    translateX: values[0],
    alignment: Alignment(values[1], values[2]),
    rotation: values[3],
    shadowAlignment: switch ((
      values.elementAtOrNull(4),
      values.elementAtOrNull(5),
    )) {
      (-2, -2) => null,
      (final x?, final y?) => Alignment(x, y),
      _ => null,
    },
  );

  @override
  List<double> normalize(BallState value) => [
    value.translateX,
    value.alignment.x,
    value.alignment.y,
    value.rotation,
    if (value.shadowAlignment != null) ...[
      value.shadowAlignment!.x,
      value.shadowAlignment!.y,
    ] else ...[
      -2,
      -2,
    ],
  ];
}

class _BallViewState extends State<BallView> with TickerProviderStateMixin {
  static const double _ballHeight = 36;
  static const double _threshold = 60;
  static const double _shadowHeight = 12;

  late final SequenceMotionController<BallPhase, BallState> controller;
  late final SequenceMotionController<BallPhase, Size> shadowController;

  @override
  void initState() {
    super.initState();
    controller = SequenceMotionController<BallPhase, BallState>(
      converter: const BallStateConverter(),
      initialValue: BallState(
        translateX: -_ballHeight,
        alignment: Alignment.topLeft,
        rotation: 0,
      ),
      motion: Motion.linear(const Duration(milliseconds: 700)),
      vsync: this,
    );
    shadowController = SequenceMotionController(
      converter: const SizeMotionConverter(),
      initialValue: Size(0, 0),
      motion: Motion.bouncySpring(),
      vsync: this,
    );
  }

  @override
  Widget build(BuildContext context) {
    effect(context, () {
      final notification = widget.scrollMetric;
      final value = notification();
      if (value == null) return;
      if (!(controller.currentSequencePhase == null ||
          controller.currentSequencePhase == BallPhase.idle)) {
        return;
      }

      switch (value.pixels) {
        case <= 0 when -value.pixels < _threshold:
          final progress = -value.pixels / _threshold;
          controller.value = BallState(
            translateX: -_ballHeight * (1 - progress),
            alignment: Alignment(-1 + progress, -1),
            shadowAlignment: Alignment(-1 + progress, -1),
            rotation: progress * 2 * pi,
          );
          shadowController.value = Size(_ballHeight, _shadowHeight);
        case <= 0 when -value.pixels >= _threshold:
          widget.onPhaseChanged(PhaseSettled(.bouncingDown));
          controller.playSequence(
            .statesWithMotions({
              .bouncingDown: (
                BallState(
                  translateX: 0,
                  alignment: Alignment.bottomCenter,
                  shadowAlignment: Alignment(0, 0.6),
                  rotation: pi * 2,
                ),
                .curved(Duration(milliseconds: 400), Curves.decelerate),
              ),
              .bouncingUp: (
                BallState(
                  translateX: 0,
                  alignment: Alignment.topCenter,
                  shadowAlignment: Alignment(0, 0.6),
                  rotation: pi / 2,
                ),
                .curved(Duration(milliseconds: 400), Curves.decelerate),
              ),
            }, loop: LoopMode.loop),
            onTransition: (value) => widget.onPhaseChanged(value),
          );
          shadowController.playSequence(
            .statesWithMotions({
              .bouncingDown: (
                Size(_ballHeight, _shadowHeight),
                .snappySpring().segment(length: 0.3),
              ),
              .bouncingUp: (
                Size(_ballHeight * 0.8, _shadowHeight * 0.6),
                .snappySpring().segment(length: 0.2),
              ),
            }, loop: LoopMode.loop),
            onTransition: (value) => widget.onPhaseChanged(value),
          );

          Future.delayed(const Duration(milliseconds: 3000), () {
            controller.playSequence(
              .statesWithMotions({
                .loaded: (
                  BallState(
                    translateX: 0,
                    alignment: Alignment.topCenter,
                    shadowAlignment: Alignment.topCenter,
                    rotation: 0,
                  ),
                  .bouncySpring().segment(length: 0.3),
                ),
                .release: (
                  BallState(
                    translateX: 0,
                    alignment: Alignment.topCenter,
                    shadowAlignment: Alignment.topCenter,
                    rotation: 0,
                  ),
                  .none(),
                ),
                .completed: (
                  BallState(
                    translateX: _ballHeight,
                    alignment: Alignment.topRight,
                    shadowAlignment: Alignment.topRight,
                    rotation: 0,
                  ),
                  .bouncySpring().segment(length: 0.3),
                ),
                .idle: (
                  BallState(
                    translateX: -_ballHeight,
                    alignment: Alignment.topLeft,
                    rotation: 0,
                  ),
                  .none(),
                ),
              }),
              onTransition: (value) => widget.onPhaseChanged(value),
            );
            shadowController.value = Size(_ballHeight, _shadowHeight);
          });
      }
    });
    return Positioned(
      height: _threshold + 40,
      top: 0,
      left: 0,
      right: 0,
      child: Stack(
        children: [
          AnimatedBuilder(
            animation: .merge([controller, shadowController]),
            builder: (context, child) => Align(
              alignment:
                  controller.value.shadowAlignment ??
                  controller.value.alignment,
              child: Transform.translate(
                offset: Offset(controller.value.translateX, _ballHeight - 4),
                child: Container(
                  decoration: ShapeDecoration(
                    shape: OvalBorder(),
                    color: Colors.blueGrey.withValues(alpha: 0.2),
                  ),
                  height: shadowController.value.height,
                  width: shadowController.value.width,
                ),
              ),
            ),
          ),
          AnimatedBuilder(
            animation: controller,
            builder: (context, child) => Align(
              alignment: controller.value.alignment,
              child: Transform.translate(
                offset: Offset(controller.value.translateX, 0),
                child: Transform.rotate(
                  angle: controller.value.rotation,
                  child: child!,
                ),
              ),
            ),
            child: Image.asset(
              'assets/basketball.png',
              height: _ballHeight,
              width: _ballHeight,
            ),
          ),
        ],
      ),
    );
  }
}

@Preview(name: 'HomeView')
Widget homeViewPreview() {
  return const HomeView();
}
