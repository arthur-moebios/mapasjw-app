import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/mobile_api.dart';
import '../models/attendance.dart' show parseIsoDate;
import '../models/cart.dart' show weekdayAbbr;
import '../models/field_public_view.dart';
import '../state/mobile_app_controller.dart';
import '../theme/app_colors.dart';
import 'native_state_message.dart';

/// Abre o mapa externo; troque nos testes.
Future<bool> Function(Uri uri) fieldMapLauncher = (uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

/// Aba "Campo" somente leitura: a saída em destaque e as próximas.
class FieldPublicViewScreen extends ConsumerStatefulWidget {
  const FieldPublicViewScreen({super.key});

  @override
  ConsumerState<FieldPublicViewScreen> createState() =>
      _FieldPublicViewScreenState();
}

class _FieldPublicViewScreenState extends ConsumerState<FieldPublicViewScreen> {
  FieldPublicView? _data;
  Object? _error;
  bool _loading = true;
  int? _congregationId;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _congregationId = ref
        .read(mobileAppControllerProvider)
        .value
        ?.selectedCongregationId;
    _load();
  }

  Future<void> _load({bool keepContent = false}) async {
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
      if (!keepContent) _data = null;
    });
    try {
      final data = await ref
          .read(mobileAppControllerProvider.notifier)
          .loadFieldPublicView();
      if (!mounted || request != _request) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted || request != _request) return;
      setState(() {
        _error = error;
        _loading = false;
        _data = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int?>(
      mobileAppControllerProvider.select(
        (value) => value.value?.selectedCongregationId,
      ),
      (previous, next) {
        if (next != _congregationId) {
          _congregationId = next;
          _load();
        }
      },
    );
    final data = _data;
    if (data == null) {
      if (_loading) return const Center(child: CircularProgressIndicator());
      return StateMessage(
        icon: Icons.cloud_off_outlined,
        title: 'Não foi possível carregar',
        message: fieldErrorText(_error),
        action: TextButton.icon(
          onPressed: () => _load(),
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Tentar novamente'),
        ),
      );
    }
    final featured = data.featured;
    return RefreshIndicator(
      onRefresh: () => _load(keepContent: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 30),
        children: [
          Text('Campo', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 14),
          if (featured == null)
            const _EmptyCard()
          else ...[
            if (data.upcomingNotice)
              const Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: AppChip(
                    'Próxima saída',
                    tone: AppChipTone.amber,
                    icon: Icons.event_outlined,
                  ),
                ),
              ),
            _FeaturedCard(outing: featured),
          ],
          if (data.others.isNotEmpty) ...[
            const SizedBox(height: 24),
            const Text(
              'Próximas saídas',
              style: TextStyle(
                color: AppColors.ink,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
            for (final outing in data.others) _UpcomingTile(outing: outing),
          ],
        ],
      ),
    );
  }
}

/// Texto do erro: StateError traz a mensagem do app; o resto vem da API.
String fieldErrorText(Object? error) {
  if (error is StateError) return error.message.toString();
  if (error == null) return 'Verifique a conexão e tente novamente.';
  return MobileApi.messageForError(error);
}

Future<void> _openMap(BuildContext context, FieldPublicOuting outing) async {
  final uri = outing.mapUri;
  if (uri == null) return;
  var opened = false;
  try {
    opened = await fieldMapLauncher(uri);
  } on Object {
    opened = false;
  }
  if (!opened && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Não foi possível abrir o mapa.')),
    );
  }
}

BoxDecoration _card({bool cancelled = false}) => BoxDecoration(
  color: Colors.white,
  borderRadius: BorderRadius.circular(22),
  border: Border.all(color: cancelled ? AppColors.grayLine : AppColors.border),
);

class _EmptyCard extends StatelessWidget {
  const _EmptyCard();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
    decoration: _card(),
    child: const Column(
      children: [
        Icon(Icons.event_busy_outlined, size: 40, color: AppColors.gray),
        SizedBox(height: 10),
        Text(
          'Nenhuma saída marcada para esta semana',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: AppColors.ink,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}

class _FeaturedCard extends StatelessWidget {
  const _FeaturedCard({required this.outing});

  final FieldPublicOuting outing;

  @override
  Widget build(BuildContext context) {
    final cancelled = outing.cancelled;
    final ink = cancelled ? AppColors.gray : AppColors.ink;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: _card(cancelled: cancelled),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  outing.dateLabel,
                  style: TextStyle(
                    color: ink,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    decoration: cancelled ? TextDecoration.lineThrough : null,
                  ),
                ),
              ),
              if (cancelled)
                const AppChip('Cancelada', tone: AppChipTone.gray),
            ],
          ),
          if (outing.time != null) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(Icons.schedule_outlined, size: 18, color: AppColors.muted),
                const SizedBox(width: 6),
                Text(
                  outing.time!,
                  style: TextStyle(
                    color: ink,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          if (outing.address != null)
            _Line(icon: Icons.place_outlined, text: outing.address!),
          if (outing.reference != null)
            _Line(
              icon: Icons.info_outline_rounded,
              text: 'Ref.: ${outing.reference}',
              muted: true,
            ),
          if (outing.leader != null)
            _Line(icon: Icons.person_outline_rounded, text: outing.leader!),
          if (outing.groups.isNotEmpty) ...[
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final group in outing.groups)
                  AppChip(group, icon: Icons.groups_outlined),
              ],
            ),
          ],
          if (outing.note != null) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.amberSoft,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                outing.note!,
                style: const TextStyle(color: AppColors.amber),
              ),
            ),
          ],
          if (outing.mapUri != null && !cancelled) ...[
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () => _openMap(context, outing),
              icon: const Icon(Icons.map_outlined),
              label: const Text('Abrir no mapa'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.icon, required this.text, this.muted = false});

  final IconData icon;
  final String text;
  final bool muted;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 19, color: AppColors.muted),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              color: muted ? AppColors.muted : AppColors.ink,
              fontWeight: muted ? FontWeight.w500 : FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
}

class _UpcomingTile extends StatelessWidget {
  const _UpcomingTile({required this.outing});

  final FieldPublicOuting outing;

  @override
  Widget build(BuildContext context) {
    final date = parseIsoDate(outing.date);
    final cancelled = outing.cancelled;
    final details = [
      ?outing.time,
      ?outing.address,
    ].join(' · ');
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      decoration: _card(cancelled: cancelled),
      child: Row(
        children: [
          SizedBox(
            width: 44,
            child: Column(
              children: [
                Text(
                  date == null ? '' : weekdayAbbr(date),
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  date?.day.toString() ?? outing.date,
                  style: TextStyle(
                    color: cancelled ? AppColors.gray : AppColors.ink,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  details.isEmpty ? 'Saída de campo' : details,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: cancelled ? AppColors.gray : AppColors.ink,
                    fontWeight: FontWeight.w700,
                    decoration: cancelled ? TextDecoration.lineThrough : null,
                  ),
                ),
                if (outing.leader != null)
                  Text(
                    outing.leader!,
                    style: const TextStyle(color: AppColors.muted, fontSize: 13),
                  ),
              ],
            ),
          ),
          if (cancelled)
            const AppChip('Cancelada', tone: AppChipTone.gray)
          else if (outing.mapUri != null)
            IconButton(
              tooltip: 'Abrir no mapa',
              icon: const Icon(Icons.map_outlined),
              onPressed: () => _openMap(context, outing),
            ),
        ],
      ),
    );
  }
}
