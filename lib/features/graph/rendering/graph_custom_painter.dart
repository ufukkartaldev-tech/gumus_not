import 'package:flutter/material.dart';
import '../models/graph_models.dart';
import '../constants/graph_constants.dart';

/// Custom painter for graph rendering
/// Separates rendering logic from UI and physics
class GraphCustomPainter extends CustomPainter {
  final List<GraphNode> nodes;
  final List<GraphEdge> edges;
  final ThemeData theme;
  final bool showPerformanceOverlay;
  final Map<String, dynamic>? performanceStats;
  final String? focusedNodeId;
  final Set<String> highlightedNodeIds;

  static const List<Color> _tagPalette = [
    Color(0xFF6366F1), // Indigo
    Color(0xFF14B8A6), // Teal
    Color(0xFFF59E0B), // Amber
    Color(0xFFEC4899), // Pink
    Color(0xFF10B981), // Emerald
    Color(0xFF3B82F6), // Blue
    Color(0xFFA855F7), // Purple
    Color(0xFFF97316), // Orange
    Color(0xFF06B6D4), // Cyan
    Color(0xFFEF4444), // Red
  ];

  GraphCustomPainter({
    required this.nodes,
    required this.edges,
    required this.theme,
    this.showPerformanceOverlay = false,
    this.performanceStats,
    this.focusedNodeId,
    this.highlightedNodeIds = const {},
  });

  static Color colorForTag(String tag) {
    var hash = 0;
    for (final unit in tag.toLowerCase().codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    return _tagPalette[hash % _tagPalette.length];
  }

  bool get _hasFocus => focusedNodeId != null;

  @override
  void paint(Canvas canvas, Size size) {
    _paintEdges(canvas);
    _paintNodes(canvas);

    if (showPerformanceOverlay) {
      _paintPerformanceOverlay(canvas, size);
    }
  }

  void _paintEdges(Canvas canvas) {
    final defaultPaint = GraphConstants.getEdgePaint();
    final dimmedPaint = Paint()
      ..color = defaultPaint.color.withValues(alpha: 0.12)
      ..strokeWidth = 0.8
      ..style = PaintingStyle.stroke;
    final activePaint = Paint()
      ..color = theme.colorScheme.primary.withValues(alpha: 0.85)
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;

    for (final edge in edges) {
      final isHighlightedEdge = _hasFocus &&
          (edge.source.id == focusedNodeId || edge.target.id == focusedNodeId);
      final paint = !_hasFocus
          ? defaultPaint
          : (isHighlightedEdge ? activePaint : dimmedPaint);
      canvas.drawLine(edge.source.position, edge.target.position, paint);
    }
  }

  void _paintNodes(Canvas canvas) {
    final textPainter = TextPainter(textDirection: TextDirection.ltr);

    for (final node in nodes) {
      _paintNode(canvas, node, textPainter);
    }
  }

  void _paintNode(Canvas canvas, GraphNode node, TextPainter textPainter) {
    final radius = GraphConstants.calculateNodeRadius(node.connectionCount);
    final isFocused = _hasFocus && node.id == focusedNodeId;
    final isNeighbor = _hasFocus && highlightedNodeIds.contains(node.id);
    final isDimmed = _hasFocus && !isFocused && !isNeighbor;

    final baseColor = node.isGhost
        ? GraphConstants.ghostNodeColor
            .withValues(alpha: GraphConstants.ghostOpacity)
        : (node.primaryTag != null
            ? colorForTag(node.primaryTag!)
            : theme.primaryColor);
    final nodeColor =
        isDimmed ? baseColor.withValues(alpha: 0.18) : baseColor;

    // Paint glow for real non-dimmed nodes
    if (!node.isGhost && !isDimmed) {
      final glowPaint = GraphConstants.getGlowPaint(nodeColor, radius);
      canvas.drawCircle(
        node.position,
        radius + (isFocused ? 8 : 5),
        glowPaint,
      );
    }

    // Paint node
    final nodePaint = GraphConstants.getNodePaint(nodeColor);
    canvas.drawCircle(node.position, radius, nodePaint);

    // Subtle highlight ring around focused node
    if (isFocused) {
      final ringPaint = Paint()
        ..color = theme.colorScheme.onSurface
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0;
      canvas.drawCircle(node.position, radius + 2.5, ringPaint);
    }

    // Paint label
    _paintNodeLabel(canvas, node, radius, textPainter, isDimmed: isDimmed);
  }

  void _paintNodeLabel(
    Canvas canvas,
    GraphNode node,
    double radius,
    TextPainter textPainter, {
    bool isDimmed = false,
  }) {
    final baseStyle = GraphConstants.getLabelStyle(
      isGhost: node.isGhost,
      radius: radius,
      theme: theme,
    );
    final textStyle = isDimmed
        ? baseStyle.copyWith(
            color: (baseStyle.color ?? theme.colorScheme.onSurface)
                .withValues(alpha: 0.2),
          )
        : baseStyle;

    textPainter.text = TextSpan(text: node.label, style: textStyle);

    textPainter.layout();

    final labelPosition =
        node.position +
        Offset(-textPainter.width / 2, radius + GraphConstants.labelOffset);

    textPainter.paint(canvas, labelPosition);
  }

  void _paintPerformanceOverlay(Canvas canvas, Size size) {
    if (performanceStats == null) return;

    final textStyle = const TextStyle(
      color: Colors.white,
      fontSize: 10,
      backgroundColor: Colors.black54,
    );

    final textPainter = TextPainter(textDirection: TextDirection.ltr);

    final statsText =
        '''
Nodes: ${performanceStats!['nodeCount'] ?? 0}
Edges: ${performanceStats!['edgeCount'] ?? 0}
FPS: ${performanceStats!['fps']?.toStringAsFixed(1) ?? 'N/A'}
Frame: ${performanceStats!['averageFrameTime']?.toStringAsFixed(1) ?? 'N/A'}ms
Quadtree: ${performanceStats!['leafCount'] ?? 0} leaves
''';

    textPainter.text = TextSpan(text: statsText, style: textStyle);
    textPainter.layout();

    final overlayPosition = Offset(10, 10);
    textPainter.paint(canvas, overlayPosition);
  }

  @override
  bool shouldRepaint(covariant GraphCustomPainter oldDelegate) {
    return nodes != oldDelegate.nodes ||
        edges != oldDelegate.edges ||
        theme != oldDelegate.theme ||
        showPerformanceOverlay != oldDelegate.showPerformanceOverlay ||
        focusedNodeId != oldDelegate.focusedNodeId;
  }

  /// Find node at position (for tap detection)
  GraphNode? findNodeAtPosition(Offset position, double maxDistance) {
    GraphNode? closestNode;
    double closestDistance = maxDistance;

    for (final node in nodes) {
      final distance = (node.position - position).distance;
      if (distance < closestDistance) {
        closestDistance = distance;
        closestNode = node;
      }
    }

    return closestNode;
  }

  /// Get bounding box of all nodes
  Rect getBoundingBox() {
    if (nodes.isEmpty) {
      return Rect.zero;
    }

    double minX = double.infinity;
    double minY = double.infinity;
    double maxX = double.negativeInfinity;
    double maxY = double.negativeInfinity;

    for (final node in nodes) {
      minX = node.position.dx < minX ? node.position.dx : minX;
      minY = node.position.dy < minY ? node.position.dy : minY;
      maxX = node.position.dx > maxX ? node.position.dx : maxX;
      maxY = node.position.dy > maxY ? node.position.dy : maxY;
    }

    // Add padding
    const padding = 50.0;
    return Rect.fromLTRB(
      minX - padding,
      minY - padding,
      maxX + padding,
      maxY + padding,
    );
  }
}
