import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'sound.dart';

class HockeyConstants {
  static const double w = 300;
  static const double h = 660;
  static const double board = 10;
  static const double cornerR = 34;
  static const double innerL = board;
  static const double innerR = w - board;
  static const double innerT = board;
  static const double innerB = h - board;

  static const double paddleW = 70;
  static const double paddleH = 12;
  static const double paddleMargin = 16;
  static const double puckR = 8;

  static const double initialSpeed = 230;
  static const double speedInc = 1.035;
  static const double maxSpeed = 560;
  static const double aiChaseSpeed = 250;
  static const double aiReturnSpeed = 130;
  static const double playerKeySpeed = 380;
  static const int winScore = 7;

  static const Color youColor = Color(0xFFFF5A45);
  static const Color youDark = Color(0xFFC9432F);
  static const Color cpuColor = Color(0xFF2F6FE0);
  static const Color cpuDark = Color(0xFF1C4FB0);
  static const Color boardColor = Color(0xFF12314F);
  static const Color iceColor = Color(0xFFEEF8FF);
}

enum GameState { start, serving, playing, paused, ended }

class Paddle {
  Paddle(this.x, this.y);
  double x;
  double y;
  final double w = HockeyConstants.paddleW;
  final double h = HockeyConstants.paddleH;
}

class Puck {
  double x = HockeyConstants.w / 2;
  double y = HockeyConstants.h / 2;
  double vx = 0;
  double vy = 0;
  final double r = HockeyConstants.puckR;
}

class GoalFlash {
  GoalFlash(this.text, this.color, this.alpha);
  final String text;
  final Color color;
  double alpha;
}

class HockeyGame extends StatefulWidget {
  const HockeyGame({super.key});

  @override
  State<HockeyGame> createState() => _HockeyGameState();
}

class _HockeyGameState extends State<HockeyGame>
    with SingleTickerProviderStateMixin {
  final GlobalKey _boardKey = GlobalKey();
  final FocusNode _focusNode = FocusNode();
  final SoundFx sfx = SoundFx();
  final math.Random rnd = math.Random();

  late final Ticker _ticker;
  Duration _lastElapsed = Duration.zero;

  late Paddle player;
  late Paddle ai;
  final Puck puck = Puck();

  int youScore = 0;
  int cpuScore = 0;
  GameState state = GameState.start;
  GameState stateBeforePause = GameState.serving;
  double serveTimer = 0;
  double shakeTime = 0;
  GoalFlash? goalFlash;
  bool keyLeft = false;
  bool keyRight = false;

  bool showOverlay = true;
  String overlayTitle = 'AIホッケー';
  String overlayText = 'バーを左右に動かして、相手のシュートを跳ね返そう。\n先に7点取ったほうの勝ち！';
  String overlayButtonLabel = 'ゲームスタート';

  @override
  void initState() {
    super.initState();
    player = Paddle(
      (HockeyConstants.w - HockeyConstants.paddleW) / 2,
      HockeyConstants.innerB -
          HockeyConstants.paddleMargin -
          HockeyConstants.paddleH,
    );
    ai = Paddle(
      (HockeyConstants.w - HockeyConstants.paddleW) / 2,
      HockeyConstants.innerT + HockeyConstants.paddleMargin,
    );
    _ticker = createTicker(_onTick)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    sfx.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  // ---------- helpers ----------
  double _clamp(double v, double lo, double hi) =>
      math.max(lo, math.min(hi, v));

  void _resetPositions() {
    player.x = (HockeyConstants.w - HockeyConstants.paddleW) / 2;
    ai.x = (HockeyConstants.w - HockeyConstants.paddleW) / 2;
    puck.x = HockeyConstants.w / 2;
    puck.y = HockeyConstants.h / 2;
    puck.vx = 0;
    puck.vy = 0;
  }

  void _serve() {
    final angle = (rnd.nextDouble() * 70 - 35) * math.pi / 180;
    final dir = rnd.nextBool() ? 1 : -1;
    puck.x = HockeyConstants.w / 2;
    puck.y = HockeyConstants.h / 2;
    puck.vx = HockeyConstants.initialSpeed * math.sin(angle);
    puck.vy = HockeyConstants.initialSpeed * math.cos(angle) * dir;
    state = GameState.playing;
  }

  void _shake() {
    shakeTime = 0.35;
  }

  void _onGoal(String scorer) {
    if (scorer == 'you') {
      youScore++;
      goalFlash = GoalFlash('GOAL!', HockeyConstants.youColor, 1);
    } else {
      cpuScore++;
      goalFlash = GoalFlash('GOAL!', HockeyConstants.cpuColor, 1);
    }
    sfx.goal();
    _shake();
    _resetPositions();
    if (youScore >= HockeyConstants.winScore) {
      _endMatch('you');
      return;
    }
    if (cpuScore >= HockeyConstants.winScore) {
      _endMatch('cpu');
      return;
    }
    state = GameState.serving;
    serveTimer = 0.9;
  }

  void _endMatch(String winner) {
    state = GameState.ended;
    puck.vx = 0;
    puck.vy = 0;
    if (winner == 'you') {
      sfx.win();
      overlayTitle = '🎉 あなたの勝ち！';
      overlayText = '最終スコア YOU $youScore – $cpuScore CPU';
      overlayButtonLabel = 'もう一度あそぶ';
    } else {
      sfx.lose();
      overlayTitle = 'CPUの勝ち…';
      overlayText = '最終スコア YOU $youScore – $cpuScore CPU';
      overlayButtonLabel = 'もう一度あそぶ';
    }
    showOverlay = true;
  }

  void _onPaddleHit(Paddle paddle, bool isTop) {
    final rel = _clamp(
      (puck.x - (paddle.x + paddle.w / 2)) / (paddle.w / 2),
      -1,
      1,
    );
    const maxAngle = 62 * math.pi / 180;
    final bounceAngle = rel * maxAngle;
    final curSpeed = math.sqrt(puck.vx * puck.vx + puck.vy * puck.vy);
    final speed = math.min(
      curSpeed * HockeyConstants.speedInc,
      HockeyConstants.maxSpeed,
    );
    puck.vx = speed * math.sin(bounceAngle);
    final dirY = isTop ? 1 : -1;
    puck.vy = dirY * (speed * math.cos(bounceAngle)).abs();
    puck.y = isTop
        ? paddle.y + paddle.h + puck.r + 0.5
        : paddle.y - puck.r - 0.5;
    sfx.hit();
  }

  // ---------- ai ----------
  void _updateAI(double dt) {
    final aiCenter = ai.x + ai.w / 2;
    double targetCenter;
    if (puck.vy < 0) {
      targetCenter = _clamp(
        puck.x + puck.vx * 0.12,
        HockeyConstants.innerL + ai.w / 2,
        HockeyConstants.innerR - ai.w / 2,
      );
      final diff = targetCenter - aiCenter;
      final maxStep = HockeyConstants.aiChaseSpeed * dt;
      ai.x = _clamp(
        ai.x + _clamp(diff, -maxStep, maxStep),
        HockeyConstants.innerL,
        HockeyConstants.innerR - ai.w,
      );
    } else {
      targetCenter = HockeyConstants.w / 2;
      final diff = targetCenter - aiCenter;
      final maxStep = HockeyConstants.aiReturnSpeed * dt;
      ai.x = _clamp(
        ai.x + _clamp(diff, -maxStep, maxStep),
        HockeyConstants.innerL,
        HockeyConstants.innerR - ai.w,
      );
    }
  }

  // ---------- physics ----------
  void _updatePuck(double dt) {
    puck.x += puck.vx * dt;
    puck.y += puck.vy * dt;

    if (puck.x - puck.r <= HockeyConstants.innerL) {
      puck.x = HockeyConstants.innerL + puck.r;
      puck.vx = puck.vx.abs();
      sfx.wall();
    } else if (puck.x + puck.r >= HockeyConstants.innerR) {
      puck.x = HockeyConstants.innerR - puck.r;
      puck.vx = -puck.vx.abs();
      sfx.wall();
    }

    if (puck.vy < 0 && puck.y - puck.r <= ai.y + ai.h) {
      if (puck.x + puck.r >= ai.x &&
          puck.x - puck.r <= ai.x + ai.w &&
          puck.y - puck.r >= ai.y - 24) {
        _onPaddleHit(ai, true);
      } else if (puck.y - puck.r <= HockeyConstants.innerT) {
        _onGoal('you');
        return;
      }
    }
    if (puck.vy > 0 && puck.y + puck.r >= player.y) {
      if (puck.x + puck.r >= player.x &&
          puck.x - puck.r <= player.x + player.w &&
          puck.y + puck.r <= player.y + player.h + 24) {
        _onPaddleHit(player, false);
      } else if (puck.y + puck.r >= HockeyConstants.innerB) {
        _onGoal('cpu');
        return;
      }
    }
  }

  // ---------- input ----------
  void _handlePointer(Offset globalPosition) {
    final box = _boardKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final local = box.globalToLocal(globalPosition);
    final scale = HockeyConstants.w / box.size.width;
    final logicalX = local.dx * scale;
    player.x = _clamp(
      logicalX - player.w / 2,
      HockeyConstants.innerL,
      HockeyConstants.innerR - player.w,
    );
  }

  void _togglePause() {
    if (state == GameState.playing || state == GameState.serving) {
      stateBeforePause = state;
      state = GameState.paused;
      showOverlay = true;
      overlayTitle = '一時停止';
      overlayText = 'いつでも再開できます。';
      overlayButtonLabel = '再開する';
    } else if (state == GameState.paused) {
      _resumeFromPause();
    }
    setState(() {});
  }

  void _resumeFromPause() {
    state = stateBeforePause;
    showOverlay = false;
    setState(() {});
  }

  void _onActionPressed() {
    if (state == GameState.paused) {
      _resumeFromPause();
      return;
    }
    if (state == GameState.ended) {
      youScore = 0;
      cpuScore = 0;
    }
    _resetPositions();
    showOverlay = false;
    state = GameState.serving;
    serveTimer = 0.7;
    setState(() {});
  }

  void _onResetPressed() {
    youScore = 0;
    cpuScore = 0;
    _resetPositions();
    state = GameState.start;
    showOverlay = true;
    overlayTitle = 'AIホッケー';
    overlayText = 'バーを左右に動かして、相手のシュートを跳ね返そう。\n先に7点取ったほうの勝ち！';
    overlayButtonLabel = 'ゲームスタート';
    setState(() {});
  }

  void _toggleSound() {
    setState(() {
      sfx.enabled = !sfx.enabled;
    });
  }

  // ---------- loop ----------
  void _onTick(Duration elapsed) {
    double dt = (elapsed - _lastElapsed).inMicroseconds / 1e6;
    _lastElapsed = elapsed;
    dt = math.min(dt, 1 / 30);
    if (dt <= 0) return;

    if (keyLeft) {
      player.x = _clamp(
        player.x - HockeyConstants.playerKeySpeed * dt,
        HockeyConstants.innerL,
        HockeyConstants.innerR - player.w,
      );
    }
    if (keyRight) {
      player.x = _clamp(
        player.x + HockeyConstants.playerKeySpeed * dt,
        HockeyConstants.innerL,
        HockeyConstants.innerR - player.w,
      );
    }

    if (state == GameState.serving) {
      serveTimer -= dt;
      _updateAI(dt);
      if (serveTimer <= 0) _serve();
    } else if (state == GameState.playing) {
      _updateAI(dt);
      _updatePuck(dt);
    }

    if (goalFlash != null) {
      goalFlash!.alpha -= dt * 1.2;
      if (goalFlash!.alpha <= 0) goalFlash = null;
    }

    if (shakeTime > 0) {
      shakeTime = math.max(0, shakeTime - dt);
    }

    setState(() {});
  }

  Offset _shakeOffset() {
    if (shakeTime <= 0) return Offset.zero;
    final progress = 1 - shakeTime / 0.35;
    final decay = 1 - progress;
    final osc = math.sin(progress * math.pi * 4);
    return Offset(osc * 5 * decay, -osc * 3 * decay);
  }

  void _handleKey(KeyEvent event) {
    final key = event.logicalKey;
    final isLeft =
        key == LogicalKeyboardKey.arrowLeft || key == LogicalKeyboardKey.keyA;
    final isRight =
        key == LogicalKeyboardKey.arrowRight || key == LogicalKeyboardKey.keyD;
    if (event is KeyDownEvent) {
      if (isLeft) keyLeft = true;
      if (isRight) keyRight = true;
      if (key == LogicalKeyboardKey.keyP) _togglePause();
    } else if (event is KeyUpEvent) {
      if (isLeft) keyLeft = false;
      if (isRight) keyRight = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.topCenter,
            radius: 1.2,
            colors: [Color(0xFFEEF6FD), Color(0xFFDCEBF9)],
          ),
        ),
        child: KeyboardListener(
          focusNode: _focusNode,
          autofocus: true,
          onKeyEvent: _handleKey,
          child: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                return Column(
                  children: [
                    const SizedBox(height: 12),
                    ShaderMask(
                      shaderCallback: (rect) => const LinearGradient(
                        colors: [
                          HockeyConstants.youColor,
                          HockeyConstants.cpuColor,
                        ],
                      ).createShader(rect),
                      child: const Text(
                        'AI ホッケー',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    _buildScoreRow(),
                    Expanded(
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: AspectRatio(
                            aspectRatio: HockeyConstants.w / HockeyConstants.h,
                            child: Transform.translate(
                              offset: _shakeOffset(),
                              child: _buildBoard(),
                            ),
                          ),
                        ),
                      ),
                    ),
                    _buildControls(),
                    const SizedBox(height: 8),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildScoreRow() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        children: [
          Expanded(child: _scoreBox('YOU', youScore, HockeyConstants.youColor)),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              '–',
              style: TextStyle(
                color: Color(0xFF5C7590),
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          Expanded(child: _scoreBox('CPU', cpuScore, HockeyConstants.cpuColor)),
        ],
      ),
    );
  }

  Widget _scoreBox(String label, int score, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF0F2033),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color, width: 2),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '$score',
            style: const TextStyle(
              color: Color(0xFFEAF3FF),
              fontSize: 28,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBoard() {
    return Container(
      key: _boardKey,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFCFE0F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 30,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      padding: const EdgeInsets.all(10),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Stack(
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanDown: (d) =>
                  setState(() => _handlePointer(d.globalPosition)),
              onPanUpdate: (d) =>
                  setState(() => _handlePointer(d.globalPosition)),
              child: CustomPaint(
                size: Size.infinite,
                painter: RinkPainter(
                  player: player,
                  ai: ai,
                  puck: puck,
                  goalFlash: goalFlash,
                ),
              ),
            ),
            if (showOverlay) _buildOverlay(),
          ],
        ),
      ),
    );
  }

  Widget _buildOverlay() {
    return Positioned.fill(
      child: Container(
        color: const Color(0xD3091727),
        padding: const EdgeInsets.all(24),
        child: Center(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  overlayTitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  overlayText,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFFC6D6EA),
                    fontSize: 13.5,
                    height: 1.6,
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: _onActionPressed,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: HockeyConstants.youColor,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 22,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: Text(
                    overlayButtonLabel,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildControls() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _panelButton(
                  state == GameState.paused ? '再開' : '一時停止',
                  _togglePause,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(child: _panelButton('リセット', _onResetPressed)),
              const SizedBox(width: 10),
              Expanded(
                child: _panelButton(
                  sfx.enabled ? '🔊 サウンド' : '🔇 サウンド',
                  _toggleSound,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTapDown: (_) => setState(() => keyLeft = true),
                  onTapUp: (_) => setState(() => keyLeft = false),
                  onTapCancel: () => setState(() => keyLeft = false),
                  child: _holdButton('←'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GestureDetector(
                  onTapDown: (_) => setState(() => keyRight = true),
                  onTapUp: (_) => setState(() => keyRight = false),
                  onTapCancel: () => setState(() => keyRight = false),
                  child: _holdButton('→'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _panelButton(String label, VoidCallback onPressed) {
    return ElevatedButton(
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF14283F),
        padding: const EdgeInsets.symmetric(vertical: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: const BorderSide(color: Color(0xFFCFE0F0)),
        ),
        elevation: 0,
      ),
      child: Text(
        label,
        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
      ),
    );
  }

  Widget _holdButton(String label) {
    return Container(
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFCFE0F0)),
      ),
      child: Text(
        label,
        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
      ),
    );
  }
}

class RinkPainter extends CustomPainter {
  RinkPainter({
    required this.player,
    required this.ai,
    required this.puck,
    required this.goalFlash,
  });

  final Paddle player;
  final Paddle ai;
  final Puck puck;
  final GoalFlash? goalFlash;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / HockeyConstants.w;
    canvas.save();
    canvas.scale(scale);
    _paintLogical(canvas);
    canvas.restore();
  }

  void _paintLogical(Canvas canvas) {
    const w = HockeyConstants.w;
    const h = HockeyConstants.h;
    const board = HockeyConstants.board;
    const cornerR = HockeyConstants.cornerR;
    const innerL = HockeyConstants.innerL;
    const innerR = HockeyConstants.innerR;
    const innerT = HockeyConstants.innerT;
    const innerB = HockeyConstants.innerB;

    // outer board
    final outerRRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(0, 0, w, h),
      const Radius.circular(cornerR),
    );
    canvas.drawRRect(outerRRect, Paint()..color = HockeyConstants.boardColor);

    // inner ice, clipped
    final innerRRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(board, board, w - board * 2, h - board * 2),
      const Radius.circular(cornerR - board),
    );
    canvas.save();
    canvas.clipRRect(innerRRect);
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, w, h),
      Paint()..color = HockeyConstants.iceColor,
    );

    final gridPaint = Paint()
      ..color = const Color(0xFFBFE0F5)
      ..strokeWidth = 1;
    for (double gy = innerT + 20; gy < innerB; gy += 20) {
      canvas.drawLine(Offset(innerL, gy), Offset(innerR, gy), gridPaint);
    }

    final guidePaint = Paint()
      ..color = const Color(0xFF3D7FD6)
      ..strokeWidth = 2;
    for (final gy in [h * 0.28, h * 0.72]) {
      canvas.drawLine(Offset(innerL, gy), Offset(innerR, gy), guidePaint);
    }

    final centerLinePaint = Paint()
      ..color = const Color(0xFFE6483A)
      ..strokeWidth = 3;
    canvas.drawLine(
      Offset(innerL, h / 2),
      Offset(innerR, h / 2),
      centerLinePaint,
    );

    canvas.drawCircle(
      const Offset(w / 2, h / 2),
      42,
      Paint()
        ..color = const Color(0xFF3D7FD6)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    canvas.drawCircle(
      const Offset(w / 2, h / 2),
      4,
      Paint()..color = const Color(0xFFE6483A),
    );

    canvas.drawArc(
      Rect.fromCircle(center: const Offset(w / 2, innerT + 4), radius: 46),
      0,
      math.pi,
      false,
      Paint()..color = HockeyConstants.cpuColor.withValues(alpha: 0.08),
    );
    canvas.drawArc(
      Rect.fromCircle(center: const Offset(w / 2, innerB - 4), radius: 46),
      math.pi,
      math.pi,
      false,
      Paint()..color = HockeyConstants.youColor.withValues(alpha: 0.08),
    );

    _drawDashedLine(
      canvas,
      const Offset(innerL, innerT + 3),
      const Offset(innerR, innerT + 3),
      Paint()
        ..color = HockeyConstants.cpuColor
        ..strokeWidth = 2,
    );
    _drawDashedLine(
      canvas,
      const Offset(innerL, innerB - 3),
      const Offset(innerR, innerB - 3),
      Paint()
        ..color = HockeyConstants.youColor
        ..strokeWidth = 2,
    );

    canvas.restore();

    _drawPaddle(canvas, ai, HockeyConstants.cpuColor, HockeyConstants.cpuDark);
    _drawPaddle(
      canvas,
      player,
      HockeyConstants.youColor,
      HockeyConstants.youDark,
    );
    _drawPuck(canvas);

    if (goalFlash != null) {
      final tp = TextPainter(
        text: TextSpan(
          text: goalFlash!.text,
          style: TextStyle(
            color: goalFlash!.color.withValues(
              alpha: goalFlash!.alpha.clamp(0, 1),
            ),
            fontSize: 40,
            fontWeight: FontWeight.w800,
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(w / 2 - tp.width / 2, h / 2 - tp.height / 2));
    }
  }

  void _drawDashedLine(
    Canvas canvas,
    Offset p1,
    Offset p2,
    Paint paint, {
    double dash = 6,
    double gap = 6,
  }) {
    final total = (p2 - p1).distance;
    if (total == 0) return;
    final dir = (p2 - p1) / total;
    double distance = 0;
    while (distance < total) {
      final start = p1 + dir * distance;
      final end = p1 + dir * math.min(distance + dash, total);
      canvas.drawLine(start, end, paint);
      distance += dash + gap;
    }
  }

  void _drawPaddle(Canvas canvas, Paddle p, Color color, Color dark) {
    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(p.x, p.y, p.w, p.h),
      Radius.circular(p.h / 2),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = color.withValues(alpha: 0.45)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    final grad = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [color, dark],
      ).createShader(Rect.fromLTWH(p.x, p.y, p.w, p.h));
    canvas.drawRRect(rrect, grad);
  }

  void _drawPuck(Canvas canvas) {
    canvas.drawCircle(
      Offset(puck.x, puck.y),
      puck.r,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    final grad = Paint()
      ..shader =
          RadialGradient(
            center: const Alignment(-0.3, -0.3),
            colors: const [Color(0xFF4A5568), Color(0xFF1C2430)],
          ).createShader(
            Rect.fromCircle(center: Offset(puck.x, puck.y), radius: puck.r),
          );
    canvas.drawCircle(Offset(puck.x, puck.y), puck.r, grad);
  }

  @override
  bool shouldRepaint(covariant RinkPainter oldDelegate) => true;
}
