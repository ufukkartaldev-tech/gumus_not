import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:connected_notebook/core/utils/turkish_text_utils.dart';
import 'package:connected_notebook/features/notes/providers/note_provider.dart';
import 'package:connected_notebook/features/graph/models/graph_models.dart';
import 'package:connected_notebook/features/graph/builder/graph_builder.dart';
import 'package:connected_notebook/features/graph/algorithms/graph_physics_engine.dart';
import 'package:connected_notebook/features/graph/rendering/graph_custom_painter.dart';
import 'package:connected_notebook/features/graph/interaction/graph_interaction_handler.dart';
import 'package:connected_notebook/features/graph/constants/graph_constants.dart';

class GraphViewScreen extends StatefulWidget {
  final bool isActive;

  const GraphViewScreen({super.key, this.isActive = true});

  @override
  State<GraphViewScreen> createState() => _GraphViewScreenState();
}

class _GraphViewScreenState extends State<GraphViewScreen> {
  // State management
  final GraphController _graphController = GraphController();
  final TransformationController _transformationController =
      TransformationController();
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String? _focusedNodeId;
  Set<String> _highlightedNodeIds = const {};

  // Services
  late GraphBuilder _graphBuilder;
  late GraphPhysicsEngine _physicsEngine;
  late GraphInteractionHandler _interactionHandler;
  GraphCustomPainter? _graphPainter;

  // Animation and timing
  Timer? _physicsTimer;
  bool _isPhysicsActive = true;
  bool _isInitialized = false;
  bool _isFrameInFlight = false;
  NoteProvider? _noteProvider;
  String _lastNotesSignature = '';

  // Performance monitoring
  final Stopwatch _frameStopwatch = Stopwatch();
  double _averageFrameTime = 0.0;

  @override
  void initState() {
    super.initState();
    _initializeServices();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _initializeGraph();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final provider = Provider.of<NoteProvider>(context, listen: false);
    if (!identical(_noteProvider, provider)) {
      _noteProvider?.removeListener(_handleNotesChanged);
      _noteProvider = provider;
      _noteProvider!.addListener(_handleNotesChanged);
    }
  }

  String _computeNotesSignature(List<dynamic> notes) {
    final buffer = StringBuffer('${notes.length}:');
    for (final note in notes) {
      buffer.write('${note.id}@${note.updatedAt},');
    }
    return buffer.toString();
  }

  void _handleNotesChanged() {
    if (!mounted || _noteProvider == null) return;
    final nextSig = _computeNotesSignature(_noteProvider!.notes);
    if (nextSig == _lastNotesSignature) return;
    _rebuildGraphForQuery(_searchQuery);
  }

  @override
  void didUpdateWidget(covariant GraphViewScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive != widget.isActive) {
      if (!widget.isActive) {
        _physicsTimer?.cancel();
      } else if (_isPhysicsActive && _isInitialized) {
        _startPhysicsLoop();
      }
    }
  }

  @override
  void dispose() {
    _noteProvider?.removeListener(_handleNotesChanged);
    _disposeServices();
    _searchController.dispose();
    _graphController.dispose();
    _transformationController.dispose();
    super.dispose();
  }

  void _initializeServices() {
    _graphBuilder = GraphBuilder();
    _physicsEngine = GraphPhysicsEngine();

    // Initialize painter with empty data (use fallback theme during initState)
    _graphPainter = GraphCustomPainter(
      nodes: [],
      edges: [],
      theme: ThemeData.dark(),
    );

    _interactionHandler = GraphInteractionHandler(
      transformationController: _transformationController,
      painter: _graphPainter!,
      onNodeTap: _handleNodeTap,
      onGraphTap: _handleGraphTap,
    );
  }

  Future<void> _disposeServices() async {
    _physicsTimer?.cancel();
    await _physicsEngine.dispose();
  }

  Future<void> _initializeGraph() async {
    await _rebuildGraphForQuery(_searchQuery);
  }

  Future<void> _rebuildGraphForQuery(String query) async {
    final allNotes = Provider.of<NoteProvider>(context, listen: false)
        .notes
        .where((n) => !n.tags.contains(NoteProvider.trashTag))
        .toList();
    _lastNotesSignature = _computeNotesSignature(allNotes);
    final trimmed = TurkishTextUtils.toLowerCase(query.trim());
    final filteredNotes = trimmed.isEmpty
        ? allNotes
        : allNotes.where((note) {
            if (TurkishTextUtils.toLowerCase(note.title).contains(trimmed)) {
              return true;
            }
            if (note.allTags.any(
              (t) => TurkishTextUtils.toLowerCase(t).contains(trimmed),
            )) {
              return true;
            }
            return false;
          }).toList();

    final screenSize = MediaQuery.of(context).size;

    // Build graph from active notes
    final graphData = _graphBuilder.buildFromNotes(filteredNotes, screenSize);
    _graphController.updateGraph(
      newNodes: graphData.nodes,
      newEdges: graphData.edges,
    );

    // Update painter with new data
    _updatePainter();
    if (mounted) {
      setState(() {});
    }

    if (graphData.nodes.isEmpty) {
      _physicsTimer?.cancel();
      _isInitialized = false;
      return;
    }

    // Initialize physics engine
    await _physicsEngine.initialize(
      nodes: graphData.nodes,
      edges: graphData.edges,
      screenSize: screenSize,
    );
    if (!mounted) return;

    _isInitialized = true;

    // Start physics loop
    _startPhysicsLoop();
  }

  void _onSearchChanged(String value) {
    setState(() => _searchQuery = value);
    _rebuildGraphForQuery(value);
  }

  void _setFocusedNode(GraphNode? node) {
    final nextId = node?.id;
    if (nextId == _focusedNodeId) return;

    final neighbors = <String>{};
    if (node != null) {
      neighbors.add(node.id);
      for (final neighbor in _graphController.getNeighbors(node)) {
        neighbors.add(neighbor.id);
      }
    }

    setState(() {
      _focusedNodeId = nextId;
      _highlightedNodeIds = neighbors;
      _updatePainter();
    });
  }

  void _updatePainter() {
    _graphPainter = GraphCustomPainter(
      nodes: _graphController.nodes,
      edges: _graphController.edges,
      theme: Theme.of(context),
      showPerformanceOverlay: _graphController.showPerformanceOverlay,
      performanceStats: _graphController.performanceStats,
      focusedNodeId: _focusedNodeId,
      highlightedNodeIds: _highlightedNodeIds,
    );

    // Update interaction handler
    _interactionHandler = GraphInteractionHandler(
      transformationController: _transformationController,
      painter: _graphPainter!,
      onNodeTap: _handleNodeTap,
      onGraphTap: _handleGraphTap,
    );
  }

  void _startPhysicsLoop() {
    if (!_isPhysicsActive || !widget.isActive) return;
    _physicsTimer?.cancel();

    _physicsTimer = Timer.periodic(
      GraphConstants.physicsFrameDuration,
      (_) => _updatePhysics(),
    );
  }

  Future<void> _updatePhysics() async {
    if (!_isPhysicsActive ||
        !widget.isActive ||
        !_isInitialized ||
        _isFrameInFlight ||
        !mounted) {
      return;
    }

    _isFrameInFlight = true;
    _frameStopwatch.start();
    final screenSize = MediaQuery.of(context).size;

    try {
      final response = await _physicsEngine.updatePhysics(
        nodes: _graphController.nodes,
        edges: _graphController.edges,
        screenSize: screenSize,
      );
      if (!mounted) return;

      if (response.hasMovement) {
        final nodeById = <String, GraphNode>{
          for (final node in response.nodes) node.id: node,
        };
        final reboundEdges = _graphController.edges
            .map(
              (edge) => edge.copyWith(
                source: nodeById[edge.source.id] ?? edge.source,
                target: nodeById[edge.target.id] ?? edge.target,
              ),
            )
            .toList(growable: false);

        _graphController.updateGraph(
          newNodes: response.nodes,
          newEdges: reboundEdges,
        );

        // Update performance stats
        if (response.stats != null) {
          final perfStats = _physicsEngine.getPerformanceStats();
          perfStats.addAll(response.stats!);
          _graphController.updatePerformanceStats(perfStats);
        }

        _updatePainter();
      }
    } catch (e) {
      debugPrint('Physics update error: $e');
    } finally {
      _frameStopwatch.stop();
      _updateFrameStats();
      _isFrameInFlight = false;
    }
  }

  void _updateFrameStats() {
    final frameTime = _frameStopwatch.elapsedMilliseconds.toDouble();
    _frameStopwatch.reset();

    // Exponential moving average
    const alpha = 0.1;
    _averageFrameTime = alpha * frameTime + (1 - alpha) * _averageFrameTime;
  }

  void _handleNodeTap(GraphNode node) {
    if (node.isGhost) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '"${node.label}" henüz oluşturulmamış bir hayalet nottur.',
          ),
        ),
      );
      return;
    }

    if (node.noteId != null) {
      final wasPhysicsActive = _isPhysicsActive;
      _togglePhysics(false);

      final noteProvider = Provider.of<NoteProvider>(context, listen: false);
      final note = noteProvider.getNoteById(node.noteId!);

      if (note != null) {
        Navigator.of(context).pushNamed('/note-editor', arguments: note).then((_) {
          if (!mounted) return;
          _rebuildGraphForQuery(_searchQuery);
          if (wasPhysicsActive) {
            _togglePhysics(true);
          }
        });
      }
    }
  }

  void _handleGraphTap() {
    // Handle empty space tap if needed
  }

  void _togglePhysics(bool active) {
    setState(() {
      _isPhysicsActive = active;
    });

    if (active) {
      _startPhysicsLoop();
    } else {
      _physicsTimer?.cancel();
      _physicsTimer = null;
    }

    _graphController.setPhysicsRunning(active);
  }

  void _togglePerformanceOverlay() {
    _graphController.togglePerformanceOverlay();
    _updatePainter();
  }

  void _resetView() {
    _interactionHandler.resetView();
  }

  void _zoomToFit() {
    _interactionHandler.zoomToFit();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hasNodes = _graphController.nodes.isNotEmpty;
    final hasSearchQuery = _searchQuery.trim().isNotEmpty;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          'Bağlantı Grafiği',
          style: TextStyle(
            color: theme.textTheme.titleLarge?.color,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.5,
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: IconThemeData(color: theme.iconTheme.color),
        actions: [
          IconButton(
            icon: Icon(
              _isPhysicsActive ? Icons.pause_rounded : Icons.play_arrow_rounded,
              color: theme.iconTheme.color,
            ),
            onPressed: () => _togglePhysics(!_isPhysicsActive),
            tooltip: _isPhysicsActive ? 'Fiziği Durdur' : 'Fiziği Başlat',
          ),
          IconButton(
            icon: Icon(
              Icons.center_focus_strong_rounded,
              color: theme.iconTheme.color,
            ),
            onPressed: _resetView,
            tooltip: 'Görünümü Sıfırla',
          ),
          IconButton(
            icon: Icon(
              Icons.zoom_out_map_rounded,
              color: theme.iconTheme.color,
            ),
            onPressed: _zoomToFit,
            tooltip: 'Tümünü Gör',
          ),
          IconButton(
            icon: Icon(Icons.speed_rounded, color: theme.iconTheme.color),
            onPressed: _togglePerformanceOverlay,
            tooltip: 'Performans Göstergesi',
          ),
        ],
      ),
      body: Stack(
        children: [
          if (!hasNodes)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      hasSearchQuery
                          ? Icons.search_off_rounded
                          : Icons.hub_outlined,
                      size: 56,
                      color: theme.colorScheme.primary.withValues(alpha: 0.6),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      hasSearchQuery
                          ? 'Eşleşen düğüm bulunamadı'
                          : 'Bilgi grafiğiniz henüz boş',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      hasSearchQuery
                          ? '"$_searchQuery" ile eşleşen bir not veya etiket yok.'
                          : 'Notlarınız arasında [[Başlık]] biçiminde bağlantılar ekleyerek bilgi ağınızı oluşturabilirsiniz.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (hasSearchQuery) ...[
                      const SizedBox(height: 16),
                      OutlinedButton.icon(
                        onPressed: () {
                          _searchController.clear();
                          _onSearchChanged('');
                        },
                        icon: const Icon(Icons.clear_rounded, size: 18),
                        label: const Text('Filtreyi Temizle'),
                      ),
                    ],
                  ],
                ),
              ),
            )
          else
            MouseRegion(
              onHover: (event) {
                final painter = _graphPainter;
                if (painter == null) return;
                final scenePoint =
                    _transformationController.toScene(event.localPosition);
                final hovered = painter.findNodeAtPosition(
                  scenePoint,
                  GraphConstants.tapRadius,
                );
                _setFocusedNode(hovered);
              },
              onExit: (_) => _setFocusedNode(null),
              child: GestureDetector(
                onTapUp: (details) =>
                    _interactionHandler.handleTap(details, context),
                onDoubleTap: _interactionHandler.handleDoubleTap,
                child: InteractiveViewer(
                  transformationController: _transformationController,
                  boundaryMargin: EdgeInsets.all(GraphConstants.boundaryMargin),
                  minScale: GraphConstants.minScale,
                  maxScale: GraphConstants.maxScale,
                  child: AnimatedBuilder(
                    animation: _graphController,
                    builder: (context, child) {
                      return RepaintBoundary(
                        child: CustomPaint(
                          painter: _graphPainter,
                          size: const Size(
                            GraphConstants.canvasSize,
                            GraphConstants.canvasSize,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),

          // Compact floating search / filter bar
          Positioned(
            top: 12,
            left: 16,
            right: 16,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 380),
                child: Material(
                  elevation: 3,
                  borderRadius: BorderRadius.circular(24),
                  color: theme.cardTheme.color ?? theme.colorScheme.surface,
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: theme.dividerColor
                            .withValues(alpha: isDark ? 0.18 : 0.25),
                      ),
                    ),
                    child: TextField(
                      controller: _searchController,
                      onChanged: _onSearchChanged,
                      style: theme.textTheme.bodyMedium,
                      decoration: InputDecoration(
                        hintText: 'Düğüm veya etiket filtrele...',
                        prefixIcon: const Icon(Icons.search_rounded, size: 20),
                        suffixIcon: hasSearchQuery
                            ? IconButton(
                                icon: const Icon(Icons.close_rounded, size: 18),
                                tooltip: 'Temizle',
                                onPressed: () {
                                  _searchController.clear();
                                  _onSearchChanged('');
                                },
                              )
                            : null,
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        isDense: true,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
