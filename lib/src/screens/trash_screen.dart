import 'package:flutter/material.dart';

import '../models/journal_model.dart';
import '../models/paginated_journals.dart';
import '../models/user_session.dart';
import '../services/api_client.dart';
import '../services/journal_api_service.dart';

/// تعرض المستندات المحذوفة وتتيح استعادتها أو حذفها نهائياً.
class TrashScreen extends StatefulWidget {
  const TrashScreen({
    super.key,
    required this.session,
    required this.journalApiService,
  });

  final UserSession session;
  final JournalApiService journalApiService;

  @override
  State<TrashScreen> createState() => _TrashScreenState();
}

class _TrashScreenState extends State<TrashScreen> {
  final _searchController = TextEditingController();
  PaginatedJournals? _result;
  bool _isLoading = true;
  String? _errorMessage;
  int _currentPage = 1;

  @override
  void initState() {
    super.initState();
    _loadItems();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7F6),
      appBar: AppBar(
        title: const Text(
          'سلة المحذوفات',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        backgroundColor: const Color(0xFFF4F7F6),
        surfaceTintColor: Colors.transparent,
      ),
      body: RefreshIndicator(
        onRefresh: _loadItems,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1050),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                _buildHeader(context),
                const SizedBox(height: 16),
                _buildSearch(),
                const SizedBox(height: 16),
                _buildBody(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF7F1D1D), Color(0xFFB42318), Color(0xFFD45D52)],
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFB42318).withValues(alpha: 0.18),
            blurRadius: 22,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Wrap(
        spacing: 14,
        runSpacing: 14,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Icon(
              Icons.delete_sweep_outlined,
              color: Colors.white,
              size: 32,
            ),
          ),
          SizedBox(
            width: 650,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'المستندات المحذوفة',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'تبقى المستندات ومرفقاتها محفوظة هنا حتى استعادتها أو حذفها نهائياً.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.9),
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              '${_result?.total ?? 0} مستند',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                fontSize: 17,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearch() {
    return _Panel(
      child: TextField(
        controller: _searchController,
        decoration: InputDecoration(
          prefixIcon: const Icon(Icons.search),
          labelText: 'بحث بعنوان المستند أو رقمه أو التفاصيل',
          suffixIcon: IconButton(
            onPressed: () {
              _searchController.clear();
              _applySearch();
            },
            icon: const Icon(Icons.clear),
          ),
        ),
        onSubmitted: (_) => _applySearch(),
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const _Panel(
        child: Padding(
          padding: EdgeInsets.all(28),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    if (_errorMessage != null) {
      return _Panel(
        child: Column(
          children: [
            Text(_errorMessage!),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _loadItems,
              child: const Text('إعادة المحاولة'),
            ),
          ],
        ),
      );
    }

    final result = _result;
    if (result == null || result.items.isEmpty) {
      return const _Panel(
        child: Padding(
          padding: EdgeInsets.all(28),
          child: Column(
            children: [
              Icon(Icons.delete_outline, size: 48, color: Color(0xFF64746F)),
              SizedBox(height: 10),
              Text(
                'سلة المحذوفات فارغة',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
            ],
          ),
        ),
      );
    }

    return _Panel(
      child: Column(
        children: [
          ...result.items.map(_buildItem),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: result.page > 1
                    ? () => _changePage(result.page - 1)
                    : null,
                icon: const Icon(Icons.chevron_right),
                label: const Text('السابق'),
              ),
              FilledButton.tonalIcon(
                onPressed: result.page < result.totalPages
                    ? () => _changePage(result.page + 1)
                    : null,
                icon: const Icon(Icons.chevron_left),
                label: const Text('التالي'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildItem(JournalModel journal) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFCFDFC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE1E7E4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFFFFEFEF),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.description_outlined,
                  color: Color(0xFFB42318),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  journal.documentTitle,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              _Badge(text: journal.documentType),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _Info(label: 'رقم المستند', value: journal.documentNumber),
              _Info(label: 'التاريخ', value: journal.documentDate),
              _Info(label: 'حذف في', value: _formatDateTime(journal.deletedAt)),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                onPressed: () => _restore(journal),
                icon: const Icon(Icons.restore),
                label: const Text('استعادة'),
              ),
              OutlinedButton.icon(
                onPressed: () => _permanentlyDelete(journal),
                icon: const Icon(Icons.delete_forever_outlined),
                label: const Text('حذف نهائي'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFB42318),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _loadItems() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final result = await widget.journalApiService.fetchDeletedJournals(
        session: widget.session,
        search: _searchController.text,
        page: _currentPage,
      );

      if (!mounted) {
        return;
      }

      setState(() {
        _result = result;
      });
    } on ApiClientException catch (error) {
      setState(() {
        _errorMessage = error.message;
      });
    } catch (_) {
      setState(() {
        _errorMessage = 'تعذر تحميل سلة المحذوفات';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _applySearch() async {
    setState(() {
      _currentPage = 1;
    });
    await _loadItems();
  }

  Future<void> _changePage(int page) async {
    setState(() {
      _currentPage = page;
    });
    await _loadItems();
  }

  Future<void> _restore(JournalModel journal) async {
    try {
      await widget.journalApiService.restoreJournal(
        session: widget.session,
        journalId: journal.id,
      );
      _showMessage('تمت استعادة المستند');
      await _loadItems();
    } on ApiClientException catch (error) {
      _showMessage(error.message);
    } catch (_) {
      _showMessage('تعذر استعادة المستند');
    }
  }

  Future<void> _permanentlyDelete(JournalModel journal) async {
    final confirmed =
        await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('حذف نهائي'),
            content: Text(
              'سيتم حذف "${journal.documentTitle}" وجميع مرفقاته نهائياً، ولا يمكن التراجع عن هذا الإجراء.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFB42318),
                ),
                child: const Text('حذف نهائي'),
              ),
            ],
          ),
        ) ??
        false;

    if (!confirmed) {
      return;
    }

    try {
      await widget.journalApiService.permanentlyDeleteJournal(
        session: widget.session,
        journalId: journal.id,
      );
      _showMessage('تم حذف المستند نهائياً');
      await _loadItems();
    } on ApiClientException catch (error) {
      _showMessage(error.message);
    } catch (_) {
      _showMessage('تعذر حذف المستند نهائياً');
    }
  }

  String _formatDateTime(String value) {
    final date = DateTime.tryParse(value);
    if (date == null) {
      return value.isEmpty ? '-' : value;
    }
    final local = date.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$day/$month/${local.year} $hour:$minute';
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE1E7E4)),
      ),
      child: child,
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFFFEFEF),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Color(0xFFB42318),
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _Info extends StatelessWidget {
  const _Info({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F7F3),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        '$label: $value',
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
    );
  }
}
