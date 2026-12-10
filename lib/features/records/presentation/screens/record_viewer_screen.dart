import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdfx/pdfx.dart';
import 'package:share_plus/share_plus.dart';
import 'package:familycare/core/constants/app_colors.dart';
import 'package:familycare/core/utils/device_utils.dart';
import 'package:familycare/models/health_record_model.dart';
import 'package:familycare/services/record_service.dart';

/// Clinical health record viewer supporting in-app PDF rendering with page scrolling,
/// InteractiveViewer for images, and OpenFilex fallback for other types.
class RecordViewerScreen extends StatefulWidget {
  final HealthRecordModel record;

  const RecordViewerScreen({super.key, required this.record});

  @override
  State<RecordViewerScreen> createState() => _RecordViewerScreenState();
}

class _RecordViewerScreenState extends State<RecordViewerScreen> {
  late HealthRecordModel _record;
  PdfController? _pdfController;
  bool _isLoadingPdf = false;
  String? _pdfError;
  int _actualPageCount = 0;
  int _currentPage = 1;

  @override
  void initState() {
    super.initState();
    _record = widget.record;
    _initViewer();
  }

  void _initViewer() {
    final path = _record.localPath;
    if (path != null && path.isNotEmpty && File(path).existsSync()) {
      if (_isPdf(_record, path)) {
        _loadPdf(path);
      }
    }
  }

  bool _isPdf(HealthRecordModel record, String path) {
    return record.fileType.toUpperCase() == 'PDF' ||
        path.toLowerCase().endsWith('.pdf');
  }

  bool _isImage(HealthRecordModel record, String path) {
    final lower = path.toLowerCase();
    final type = record.fileType.toUpperCase();
    return type == 'JPG' ||
        type == 'JPEG' ||
        type == 'PNG' ||
        type == 'WEBP' ||
        lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp');
  }

  void _loadPdf(String path) {
    setState(() {
      _isLoadingPdf = true;
      _pdfError = null;
    });

    try {
      _pdfController?.dispose();
      _pdfController = PdfController(document: PdfDocument.openFile(path));
      setState(() => _isLoadingPdf = false);
    } catch (e) {
      setState(() {
        _isLoadingPdf = false;
        _pdfError = 'Could not load PDF document: $e';
      });
    }
  }

  @override
  void dispose() {
    _pdfController?.dispose();
    super.dispose();
  }

  Future<void> _shareFile() async {
    final path = _record.localPath;
    if (path == null || !File(path).existsSync()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No file available to share.')),
      );
      return;
    }
    DeviceUtils.hapticLight();
    await SharePlus.instance.share(
      ShareParams(text: _record.title, files: [XFile(path)]),
    );
  }

  Future<void> _attachOrReplaceFile() async {
    DeviceUtils.hapticLight();
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
      );

      if (files.isEmpty || files.first.path == null) return;

      final sourcePath = files.first.path!;
      final sourceFile = File(sourcePath);
      final bytes = await sourceFile.length();
      final fileSize = RecordService.formatBytes(bytes);
      final ext = sourcePath.contains('.')
          ? sourcePath.split('.').last.toUpperCase()
          : 'PDF';

      final appDocDir = await getApplicationDocumentsDirectory();
      final recordsDir = Directory('${appDocDir.path}/medical_records');
      if (!await recordsDir.exists()) {
        await recordsDir.create(recursive: true);
      }

      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final fileName = sourceFile.uri.pathSegments.last;
      final destFile = File('${recordsDir.path}/rec_${timestamp}_$fileName');
      await sourceFile.copy(destFile.path);

      final updated = _record.copyWith(
        localPath: destFile.path,
        fileSize: fileSize,
        fileType: ext,
      );

      await RecordService.updateRecord(updated);

      if (mounted) {
        setState(() {
          _record = updated;
          _initViewer();
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('File attached successfully!'),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error attaching file: $e'),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    }
  }

  Future<void> _openWithExternalApp() async {
    final path = _record.localPath;
    if (path != null && File(path).existsSync()) {
      DeviceUtils.hapticLight();
      final res = await OpenFilex.open(path);
      if (res.type != ResultType.done && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open file: ${res.message}')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF0F172A) : Colors.grey.shade100;
    final textColor = isDark ? Colors.white : AppColors.textPrimaryLight;
    final subtextColor = isDark
        ? AppColors.textMutedDark
        : AppColors.textMutedLight;

    final path = _record.localPath;
    final hasPath = path != null && path.isNotEmpty;
    final fileExists = hasPath && File(path).existsSync();

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _record.title,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              '${_record.memberName} • ${_record.category}',
              style: TextStyle(fontSize: 11, color: subtextColor),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        actions: [
          if (fileExists)
            IconButton(
              icon: const Icon(Icons.share_rounded),
              tooltip: 'Share Record',
              onPressed: _shareFile,
            ),
        ],
      ),
      body: _buildBody(fileExists, isDark, textColor, subtextColor),
    );
  }

  Widget _buildBody(
    bool fileExists,
    bool isDark,
    Color textColor,
    Color subtextColor,
  ) {
    final path = _record.localPath;

    // 1. No file attached (seeded/demo record or empty path)
    if (path == null || path.isEmpty) {
      return _buildNoFileAttachedView(isDark, textColor, subtextColor);
    }

    // 2. File path exists on model but file not found on disk / corrupt
    if (!fileExists) {
      return _buildFileNotFoundView(isDark, textColor, subtextColor, path);
    }

    // 3. File exists and is PDF
    if (_isPdf(_record, path)) {
      if (_isLoadingPdf) {
        return const Center(child: CircularProgressIndicator());
      }
      if (_pdfError != null || _pdfController == null) {
        return _buildPdfErrorView(isDark, textColor, subtextColor);
      }
      return Stack(
        children: [
          PdfView(
            controller: _pdfController!,
            scrollDirection: Axis.vertical,
            onDocumentLoaded: (doc) {
              setState(() {
                _actualPageCount = doc.pagesCount;
              });
            },
            onPageChanged: (page) {
              setState(() {
                _currentPage = page;
              });
            },
          ),
          if (_actualPageCount > 1)
            Positioned(
              bottom: 20,
              right: 20,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.75),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'Page $_currentPage of $_actualPageCount',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
        ],
      );
    }

    // 4. File exists and is Image
    if (_isImage(_record, path)) {
      return Center(
        child: InteractiveViewer(
          minScale: 0.5,
          maxScale: 4.0,
          child: Image.file(
            File(path),
            fit: BoxFit.contain,
            errorBuilder: (_, error, stackTrace) =>
                _buildCorruptImageView(isDark, textColor, subtextColor),
          ),
        ),
      );
    }

    // 5. Other file type (DOC, TXT, etc.)
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.primaryBlue.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.file_present_rounded,
                size: 48,
                color: AppColors.primaryBlue,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              _record.title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: textColor,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${_record.fileType} Document • ${_record.fileSize}',
              style: TextStyle(fontSize: 13, color: subtextColor),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBlue,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 14,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              onPressed: _openWithExternalApp,
              icon: const Icon(Icons.open_in_new_rounded),
              label: const Text(
                'Open with Device App',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNoFileAttachedView(
    bool isDark,
    Color textColor,
    Color subtextColor,
  ) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.folder_off_outlined,
                size: 48,
                color: Color(0xFFF59E0B),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFF59E0B).withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.4),
                ),
              ),
              child: const Text(
                'No file attached',
                style: TextStyle(
                  color: Color(0xFFF59E0B),
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            _record.title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: textColor,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${_record.memberName} • ${_record.date}',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: subtextColor),
          ),
          const SizedBox(height: 24),

          // Notes Section
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E293B) : AppColors.lightCard,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark ? Colors.white10 : AppColors.lightBorder,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.notes_rounded,
                      size: 18,
                      color: AppColors.secondaryTeal,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Notes',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: textColor,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  _record.doctorNotes.isNotEmpty
                      ? _record.doctorNotes
                      : 'No notes recorded.',
                  style: TextStyle(fontSize: 14, color: textColor, height: 1.4),
                ),
              ],
            ),
          ),

          const SizedBox(height: 28),

          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryBlue,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            onPressed: _attachOrReplaceFile,
            icon: const Icon(Icons.attach_file_rounded),
            label: const Text(
              'Attach file (PDF / Image)',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFileNotFoundView(
    bool isDark,
    Color textColor,
    Color subtextColor,
    String path,
  ) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFFEF4444).withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.broken_image_rounded,
                size: 48,
                color: Color(0xFFEF4444),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'File not found on this device',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Color(0xFFEF4444),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'The file previously stored at this location is missing or was removed:\n$path',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: subtextColor),
          ),
          const SizedBox(height: 20),
          if (_record.doctorNotes.isNotEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E293B) : AppColors.lightCard,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isDark ? Colors.white10 : AppColors.lightBorder,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Notes:',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      color: textColor,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _record.doctorNotes,
                    style: TextStyle(fontSize: 13, color: textColor),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryBlue,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            onPressed: _attachOrReplaceFile,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text(
              'Re-attach file',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPdfErrorView(bool isDark, Color textColor, Color subtextColor) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              size: 48,
              color: Color(0xFFEF4444),
            ),
            const SizedBox(height: 14),
            const Text(
              'Failed to render PDF document',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Color(0xFFEF4444),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _pdfError ?? 'Corrupted or unreadable format',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: subtextColor),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: _attachOrReplaceFile,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Re-attach file'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCorruptImageView(
    bool isDark,
    Color textColor,
    Color subtextColor,
  ) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.broken_image_rounded,
            size: 48,
            color: Color(0xFFEF4444),
          ),
          const SizedBox(height: 12),
          const Text(
            'Image could not be loaded',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: _attachOrReplaceFile,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Re-attach file'),
          ),
        ],
      ),
    );
  }
}
