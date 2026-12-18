import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/ingredient_approval_sheet.dart';

class AiCoachTab extends StatefulWidget {
  final void Function(ProgramProposal proposal) onShowApprovalDialog;

  const AiCoachTab({super.key, required this.onShowApprovalDialog});

  @override
  State<AiCoachTab> createState() => _AiCoachTabState();
}

class _AiCoachTabState extends State<AiCoachTab> {
  final _promptCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  static const _quickPrompts = [
    ('Malzeme Seç → 7 Günlük Plan', '__OPEN_INGREDIENTS__'),
    (
      'Günlük Pratik Plan',
      'Profilime uygun pratik karışım yemek tarifli ve sporlu günlük program hazırla'
    ),
    (
      'Bugünü Analiz Et',
      'Bugünkü durumumu, kalori dengemi ve aktif görevlerimi kısaca değerlendir'
    ),
    ('Tüm Planı Temizle', 'Bütün planları temizle'),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom(jump: true));
  }

  @override
  void dispose() {
    _promptCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _send(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    _promptCtrl.clear();
    FocusScope.of(context).unfocus();
    _scrollToBottom();

    final state = context.read<AppState>();
    try {
      final res = await state.sendCoachMessage(trimmed);
      if (!mounted) return;
      _scrollToBottom();

      if (res.tasksChanged && res.actionSummary != null) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(res.actionSummary!)));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('AI Koç hatası: $e')));
      }
    }
  }

  void _scrollToBottom({bool jump = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollCtrl.hasClients) return;
      final target = _scrollCtrl.position.maxScrollExtent;
      if (jump) {
        _scrollCtrl.jumpTo(target);
      } else {
        _scrollCtrl.animateTo(
          target,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _confirmClearChat() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sohbeti Temizle',
            style: TextStyle(fontWeight: FontWeight.w800)),
        content: const Text(
          'AI Koç sohbet geçmişi silinecek (aktif görevlerin korunur). Onaylıyor musun?',
          style: TextStyle(color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Vazgeç')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Temizle'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await context.read<AppState>().clearChatHistory();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final user = state.user!;
    final proposalById = {for (final p in state.proposals) p.id: p};

    // Any pending proposals not referenced by current chat history
    final linkedIds = state.chatMessages
        .map((m) => m.proposalId)
        .whereType<String>()
        .toSet();
    final orphanPending = state.pendingProposals
        .where((p) => !linkedIds.contains(p.id))
        .toList();

    return Column(
      children: [
        // Clean Compact Header
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 16, 10),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: AppColors.emeraldSurface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.emeraldBorder),
                ),
                child: const Icon(Icons.auto_awesome_rounded,
                    color: AppColors.emeraldBright, size: 19),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'AI Koç',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.4,
                      ),
                    ),
                    Text(
                      '${state.tasks.length} aktif görev · ${user.wakeUpTime}–${user.sleepTime} · planı sohbetle yönet',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          const TextStyle(color: AppColors.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              GestureDetector(
                onTap: state.isAiBusy
                    ? null
                    : () => showIngredientApprovalSheet(context),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: AppColors.emeraldSurface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.emeraldBorder),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.shopping_basket_outlined,
                          size: 14, color: AppColors.emeraldBright),
                      SizedBox(width: 5),
                      Text(
                        'Malzeme',
                        style: TextStyle(
                          color: AppColors.emeraldBright,
                          fontWeight: FontWeight.w800,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (state.chatMessages.isNotEmpty)
                IconButton(
                  onPressed: _confirmClearChat,
                  icon: const Icon(Icons.delete_sweep_outlined,
                      color: AppColors.muted, size: 21),
                  tooltip: 'Sohbeti Temizle',
                ),
            ],
          ),
        ),
        const Divider(height: 1),

        // Unified Conversation Stream with Inline Proposal Cards
        Expanded(
          child: ListView(
            controller: _scrollCtrl,
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
            children: [
              if (state.chatMessages.isEmpty)
                Container(
                  padding: const EdgeInsets.all(18),
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.line),
                  ),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Tek ekrandan hem danış hem planını yönet',
                        style: TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 14.5),
                      ),
                      SizedBox(height: 6),
                      Text(
                        'Doğal dilde yazabilirsin: "7 günlük yemekli program yap", "Saat 8\'e yulaf kahvaltısı ekle", "18:30 görevini 20:00 yap", "Bütün planları temizle" veya pratik karışım/kalori önerisi sor.',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12.5,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),

              ...state.chatMessages.map((msg) {
                final linkedProposal = msg.proposalId != null
                    ? proposalById[msg.proposalId!]
                    : null;
                final actionBadge = state.messageActionBadges[msg.id];

                return Column(
                  crossAxisAlignment: msg.isAssistant
                      ? CrossAxisAlignment.start
                      : CrossAxisAlignment.end,
                  children: [
                    Align(
                      alignment: msg.isAssistant
                          ? Alignment.centerLeft
                          : Alignment.centerRight,
                      child: Container(
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.of(context).size.width * 0.85,
                        ),
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 11),
                        decoration: BoxDecoration(
                          color: msg.isAssistant
                              ? AppColors.card
                              : AppColors.emerald,
                          borderRadius: BorderRadius.only(
                            topLeft: const Radius.circular(16),
                            topRight: const Radius.circular(16),
                            bottomLeft:
                                Radius.circular(msg.isAssistant ? 4 : 16),
                            bottomRight:
                                Radius.circular(msg.isAssistant ? 16 : 4),
                          ),
                          border: msg.isAssistant
                              ? Border.all(color: AppColors.line)
                              : null,
                        ),
                        child: Text(
                          msg.content,
                          style: TextStyle(
                            color: msg.isAssistant
                                ? AppColors.text
                                : const Color(0xFF041409),
                            fontWeight: msg.isAssistant
                                ? FontWeight.w400
                                : FontWeight.w700,
                            fontSize: 13.5,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ),
                    if (actionBadge != null && linkedProposal == null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10, left: 2),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.emeraldSurface,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: AppColors.emeraldBorder),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.check_circle_outline_rounded,
                                  size: 13, color: AppColors.emeraldBright),
                              const SizedBox(width: 5),
                              Text(
                                actionBadge,
                                style: const TextStyle(
                                  color: AppColors.emeraldBright,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (linkedProposal != null)
                      _InlineProposalCard(
                        proposal: linkedProposal,
                        onReview: () =>
                            widget.onShowApprovalDialog(linkedProposal),
                        onReject: () =>
                            state.rejectProposal(linkedProposal.id),
                      ),
                  ],
                );
              }),

              ...orphanPending.map((p) => _InlineProposalCard(
                    proposal: p,
                    onReview: () => widget.onShowApprovalDialog(p),
                    onReject: () => state.rejectProposal(p.id),
                  )),

              if (state.isAiBusy)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 11),
                    decoration: BoxDecoration(
                      color: AppColors.card,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.line),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.emeraldBright,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            state.chatMessages.isNotEmpty &&
                                    (state.chatMessages.last.content
                                            .toLowerCase()
                                            .contains('haftalık') ||
                                        state.chatMessages.last.content
                                            .toLowerCase()
                                            .contains('7 günlük'))
                                ? '7 günlük kişisel plan ve tarifler hazırlanıyor...'
                                : 'AI Koç düşünüyor...',
                            style: const TextStyle(
                                color: AppColors.textSecondary, fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),

        // Quick Action Chips + Input Bar
        Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(top: BorderSide(color: AppColors.line)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 32,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _quickPrompts.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, i) => GestureDetector(
                    onTap: state.isAiBusy
                        ? null
                        : () {
                            final prompt = _quickPrompts[i].$2;
                            if (prompt == '__OPEN_INGREDIENTS__') {
                              showIngredientApprovalSheet(context);
                            } else {
                              _send(prompt);
                            }
                          },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 11, vertical: 6),
                      decoration: BoxDecoration(
                        color: i == 0
                            ? AppColors.emeraldSurface
                            : AppColors.cardAlt,
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(
                          color: i == 0
                              ? AppColors.emeraldBorder
                              : AppColors.line,
                        ),
                      ),
                      child: Text(
                        _quickPrompts[i].$1,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: i == 0
                              ? AppColors.emeraldBright
                              : AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _promptCtrl,
                      onSubmitted: (v) => _send(v),
                      decoration: const InputDecoration(
                        hintText:
                            'Soru sor, program iste veya görev düzenle...',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    height: 48,
                    child: ElevatedButton(
                      onPressed: state.isAiBusy
                          ? null
                          : () => _send(_promptCtrl.text),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                      ),
                      child: const Icon(Icons.arrow_upward_rounded, size: 20),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _InlineProposalCard extends StatefulWidget {
  final ProgramProposal proposal;
  final VoidCallback onReview;
  final VoidCallback onReject;

  const _InlineProposalCard({
    required this.proposal,
    required this.onReview,
    required this.onReject,
  });

  @override
  State<_InlineProposalCard> createState() => _InlineProposalCardState();
}

class _InlineProposalCardState extends State<_InlineProposalCard> {
  int _selectedDay = 1; // 1..7 = Pzt..Paz
  int? _expandedItemIndex;

  static const _dayChips = [
    (1, 'Pzt', 'Pazartesi'),
    (2, 'Sal', 'Salı'),
    (3, 'Çar', 'Çarşamba'),
    (4, 'Per', 'Perşembe'),
    (5, 'Cum', 'Cuma'),
    (6, 'Cmt', 'Cumartesi'),
    (7, 'Paz', 'Pazar'),
  ];

  bool get _hasDayFilter {
    if (widget.proposal.isWeekly) return true;
    final distinct = <int>{};
    for (final it in widget.proposal.items) {
      if (it.dayNumbers.length < 7) distinct.addAll(it.dayNumbers);
    }
    return distinct.length > 1;
  }

  @override
  Widget build(BuildContext context) {
    final proposal = widget.proposal;
    final isPending = proposal.isPending;
    final isApproved = proposal.status == 'Approved';
    final hasDays = _hasDayFilter;
    final todayWeekday = DateTime.now().weekday;

    final visibleItems = hasDays
        ? proposal.items
            .where((it) => it.isScheduledForWeekday(_selectedDay))
            .toList()
        : proposal.items;

    final dayKcal =
        visibleItems.fold<int>(0, (sum, it) => sum + (it.calories ?? 0));
    final dayProtein =
        visibleItems.fold<int>(0, (sum, it) => sum + (it.proteinGrams ?? 0));
    final activeDayLabel = _dayChips
        .firstWhere((d) => d.$1 == _selectedDay, orElse: () => _dayChips.first)
        .$3;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isPending ? AppColors.emeraldSurface : AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isPending ? AppColors.emeraldBorder : AppColors.line,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isApproved
                    ? Icons.check_circle_rounded
                    : isPending
                        ? Icons.auto_awesome_rounded
                        : Icons.cancel_outlined,
                color: isApproved || isPending
                    ? AppColors.emeraldBright
                    : AppColors.muted,
                size: 17,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  proposal.title,
                  style: TextStyle(
                    color: isPending ? AppColors.emeraldBright : AppColors.text,
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.cardAlt,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  isPending
                      ? (proposal.isWeekly ? '7 GÜN' : 'GÜNLÜK')
                      : (isApproved ? 'ONAYLANDI' : 'İPTAL'),
                  style: TextStyle(
                    color: isApproved
                        ? AppColors.emeraldBright
                        : AppColors.muted,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),

          // Day-by-Day Filter Strip right inside the chat card!
          if (hasDays) ...[
            const SizedBox(height: 10),
            SizedBox(
              height: 32,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _dayChips.length,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (_, idx) {
                  final d = _dayChips[idx];
                  final active = _selectedDay == d.$1;
                  final isToday = d.$1 == todayWeekday;
                  return GestureDetector(
                    onTap: () => setState(() {
                      _selectedDay = d.$1;
                      _expandedItemIndex = null;
                    }),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: active ? AppColors.emerald : AppColors.cardAlt,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: active
                              ? AppColors.emerald
                              : isToday
                                  ? AppColors.emeraldBorder
                                  : AppColors.line,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            d.$2,
                            style: TextStyle(
                              color: active
                                  ? const Color(0xFF041409)
                                  : isToday
                                      ? AppColors.emeraldBright
                                      : AppColors.text,
                              fontWeight: FontWeight.w800,
                              fontSize: 11.5,
                            ),
                          ),
                          if (isToday && !active) ...[
                            const SizedBox(width: 4),
                            Container(
                              width: 4.5,
                              height: 4.5,
                              decoration: const BoxDecoration(
                                color: AppColors.emeraldBright,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  activeDayLabel,
                  style: const TextStyle(
                    color: AppColors.text,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
                if (dayKcal > 0) ...[
                  const SizedBox(width: 8),
                  Text(
                    '~$dayKcal kcal${dayProtein > 0 ? ' · ${dayProtein}g P' : ''}',
                    style: const TextStyle(
                      color: AppColors.emeraldBright,
                      fontWeight: FontWeight.w700,
                      fontSize: 11.5,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
                const Spacer(),
                const Text(
                  'Tarif için dokun',
                  style: TextStyle(color: AppColors.muted, fontSize: 10.5),
                ),
              ],
            ),
          ],

          const SizedBox(height: 8),
          if (visibleItems.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Bu gün için özel görev listelenmedi.',
                style: TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            )
          else
            ...visibleItems.asMap().entries.map((entry) {
              final i = entry.key;
              final item = entry.value;
              final expanded = _expandedItemIndex == i;
              return GestureDetector(
                onTap: item.hasRecipe
                    ? () => setState(() {
                          _expandedItemIndex = expanded ? null : i;
                        })
                    : null,
                child: Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.card.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: expanded ? AppColors.emeraldBorder : AppColors.line,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          SizedBox(
                            width: 40,
                            child: Text(
                              item.scheduledTime,
                              style: const TextStyle(
                                color: AppColors.emeraldBright,
                                fontWeight: FontWeight.w800,
                                fontSize: 11.5,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (item.hasMacros) ...[
                            const SizedBox(width: 6),
                            Text(
                              item.calories != null
                                  ? '~${item.calories} kcal'
                                  : '${item.proteinGrams}g P',
                              style: const TextStyle(
                                color: AppColors.emeraldBright,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                          if (item.hasRecipe) ...[
                            const SizedBox(width: 4),
                            Icon(
                              expanded
                                  ? Icons.keyboard_arrow_up_rounded
                                  : Icons.keyboard_arrow_down_rounded,
                              size: 16,
                              color: AppColors.muted,
                            ),
                          ],
                        ],
                      ),
                      if (expanded && item.hasRecipe) ...[
                        const SizedBox(height: 6),
                        Text(
                          item.recipeDetails!,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 11.5,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }),

          if (isPending) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: widget.onReject,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                    child: const Text('Reddet', style: TextStyle(fontSize: 12.5)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: ElevatedButton(
                    onPressed: widget.onReview,
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                    child: const Text('İncele ve Onayla',
                        style: TextStyle(fontSize: 13)),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
