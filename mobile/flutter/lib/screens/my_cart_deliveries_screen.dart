import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/mobile_api.dart';
import '../models/my_cart_day.dart';
import '../state/mobile_app_controller.dart';
import '../theme/app_colors.dart';
import 'my_cart_identify_screen.dart' show myCartErrorText;
import 'native_state_message.dart';

/// Entregas de publicações de um ponto no dia: escolher a publicação, a
/// quantidade e a observação, e ver (editar/remover) o que já foi registrado.
class MyCartDeliveriesScreen extends ConsumerStatefulWidget {
  const MyCartDeliveriesScreen({
    super.key,
    required this.pointId,
    this.spotName = '',
  });

  final int pointId;
  final String spotName;

  @override
  ConsumerState<MyCartDeliveriesScreen> createState() =>
      _MyCartDeliveriesScreenState();
}

class _MyCartDeliveriesScreenState
    extends ConsumerState<MyCartDeliveriesScreen> {
  MyCartPoint? _data;
  Object? _error;
  bool _loading = true;
  bool _saving = false;
  MyCartCatalogItem? _selected;
  int _quantity = 1;
  final _note = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _load({bool keepContent = false}) async {
    setState(() {
      _loading = true;
      _error = null;
      if (!keepContent) _data = null;
    });
    try {
      final data = await ref
          .read(mobileAppControllerProvider.notifier)
          .loadMyCartPoint(widget.pointId);
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
        _data = null;
      });
    }
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _pickPublication(List<MyCartCatalogItem> catalog) async {
    final picked = await showModalBottomSheet<MyCartCatalogItem>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _CatalogSheet(catalog: catalog, selected: _selected),
    );
    if (picked != null && mounted) setState(() => _selected = picked);
  }

  Future<void> _add() async {
    final selected = _selected;
    if (selected == null || _saving) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(mobileAppControllerProvider.notifier)
          .addMyCartDelivery(
            pointId: widget.pointId,
            publication: selected.key,
            quantity: _quantity,
            note: _note.text,
          );
      if (!mounted) return;
      setState(() {
        _selected = null;
        _quantity = 1;
        _note.clear();
      });
      _toast('Entrega registrada.');
      await _load(keepContent: true);
    } on Object catch (error) {
      if (mounted) _toast(myCartErrorText(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _edit(MyCartDelivery delivery) async {
    final result = await showModalBottomSheet<_EditResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _EditSheet(delivery: delivery),
    );
    if (result == null || !mounted) return;
    try {
      await ref
          .read(mobileAppControllerProvider.notifier)
          .updateMyCartDelivery(
            deliveryId: delivery.id,
            quantity: result.quantity,
            note: result.note,
          );
      if (!mounted) return;
      _toast('Entrega atualizada.');
      await _load(keepContent: true);
    } on Object catch (error) {
      if (mounted) _toast(myCartErrorText(error));
    }
  }

  Future<void> _remove(MyCartDelivery delivery) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remover entrega?'),
        content: Text('${delivery.quantity} × ${delivery.title}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Remover'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await ref
          .read(mobileAppControllerProvider.notifier)
          .deleteMyCartDelivery(delivery.id);
      if (!mounted) return;
      _toast('Entrega removida.');
      await _load(keepContent: true);
    } on Object catch (error) {
      if (mounted) _toast(myCartErrorText(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final title = data?.spot?.name ?? widget.spotName;
    return Scaffold(
      appBar: AppBar(title: Text(title.isEmpty ? 'Entregas' : title)),
      body: SafeArea(top: false, child: _body(data)),
    );
  }

  Widget _body(MyCartPoint? data) {
    if (data == null) {
      if (_loading) return const Center(child: CircularProgressIndicator());
      final kind = _error == null
          ? MyCartFailureKind.other
          : MobileApi.myCartFailure(_error!);
      final outOfShift = kind == MyCartFailureKind.outOfShift;
      return StateMessage(
        icon: outOfShift ? Icons.schedule_outlined : Icons.cloud_off_outlined,
        title: outOfShift ? 'Fora do turno' : 'Não foi possível carregar',
        message: myCartErrorText(_error),
        action: outOfShift
            ? null
            : TextButton.icon(
                onPressed: () => _load(),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Tentar novamente'),
              ),
      );
    }
    return RefreshIndicator(
      onRefresh: () => _load(keepContent: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
        children: [
          if (data.shifts.isNotEmpty)
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final shift in data.shifts)
                  AppChip(
                    [?shift.start, ?shift.end].join('–'),
                    icon: Icons.schedule_outlined,
                    tone: shift.inProgress
                        ? AppChipTone.primary
                        : AppChipTone.neutral,
                  ),
              ],
            ),
          const SizedBox(height: 14),
          _form(data),
          const SizedBox(height: 22),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Entregas de hoje',
                  style: TextStyle(
                    color: AppColors.ink,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (data.deliveries.isNotEmpty)
                AppChip('${data.totalQuantity} no total'),
            ],
          ),
          if (data.deliveries.isEmpty)
            Container(
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 16),
              decoration: _card(),
              child: const Column(
                children: [
                  Icon(Icons.menu_book_outlined, size: 34, color: AppColors.gray),
                  SizedBox(height: 8),
                  Text(
                    'Nenhuma entrega registrada hoje.',
                    style: TextStyle(
                      color: AppColors.ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            )
          else
            for (final delivery in data.deliveries)
              _DeliveryTile(
                delivery: delivery,
                cover: _coverOf(data, delivery),
                onEdit: () => _edit(delivery),
                onRemove: () => _remove(delivery),
              ),
        ],
      ),
    );
  }

  String? _coverOf(MyCartPoint data, MyCartDelivery delivery) {
    for (final item in data.catalog) {
      if (item.key == delivery.publication) return item.cover;
    }
    return null;
  }

  Widget _form(MyCartPoint data) {
    final selected = _selected;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Nova entrega',
            style: TextStyle(
              color: AppColors.ink,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          InkWell(
            key: const ValueKey('pick-publication'),
            borderRadius: BorderRadius.circular(14),
            onTap: data.catalog.isEmpty ? null : () => _pickPublication(data.catalog),
            child: InputDecorator(
              decoration: const InputDecoration(
                labelText: 'Publicação',
                suffixIcon: Icon(Icons.expand_more_rounded),
              ),
              child: selected == null
                  ? Text(
                      data.catalog.isEmpty
                          ? 'Nenhuma publicação disponível'
                          : 'Escolher publicação',
                      style: const TextStyle(color: AppColors.muted),
                    )
                  : Row(
                      children: [
                        _Cover(url: selected.cover, size: 28),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            selected.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Quantidade',
                  style: TextStyle(
                    color: AppColors.muted,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              _QuantityStepper(
                value: _quantity,
                onChanged: (value) => setState(() => _quantity = value),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('delivery-note'),
            controller: _note,
            textInputAction: TextInputAction.done,
            decoration: const InputDecoration(
              labelText: 'Observação (opcional)',
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: selected == null || _saving ? null : _add,
            icon: _saving
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.check_rounded),
            label: const Text('Registrar'),
          ),
        ],
      ),
    );
  }
}

BoxDecoration _card() => BoxDecoration(
  color: Colors.white,
  borderRadius: BorderRadius.circular(22),
  border: Border.all(color: AppColors.border),
);

/// Menos / quantidade / mais, de 1 a 999.
class _QuantityStepper extends StatelessWidget {
  const _QuantityStepper({required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      IconButton.outlined(
        tooltip: 'Diminuir',
        onPressed: value > 1 ? () => onChanged(value - 1) : null,
        icon: const Icon(Icons.remove_rounded),
      ),
      SizedBox(
        width: 54,
        child: Text(
          '$value',
          key: const ValueKey('quantity-value'),
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: AppColors.ink,
            fontSize: 20,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      IconButton.outlined(
        tooltip: 'Aumentar',
        onPressed: value < 999 ? () => onChanged(value + 1) : null,
        icon: const Icon(Icons.add_rounded),
      ),
    ],
  );
}

class _Cover extends StatelessWidget {
  const _Cover({required this.url, this.size = 44});

  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final resolved = resolveCoverUrl(url, MobileApi.baseUrl);
    final placeholder = Container(
      width: size,
      height: size * 1.25,
      decoration: BoxDecoration(
        color: AppColors.graySoft,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(
        Icons.menu_book_outlined,
        size: size * .55,
        color: AppColors.gray,
      ),
    );
    if (resolved == null) return placeholder;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.network(
        resolved,
        width: size,
        height: size * 1.25,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) => placeholder,
      ),
    );
  }
}

class _DeliveryTile extends StatelessWidget {
  const _DeliveryTile({
    required this.delivery,
    required this.cover,
    required this.onEdit,
    required this.onRemove,
  });

  final MyCartDelivery delivery;
  final String? cover;
  final VoidCallback onEdit;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 10),
    padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
    decoration: _card(),
    child: Row(
      children: [
        _Cover(url: cover),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                delivery.title,
                style: const TextStyle(
                  color: AppColors.ink,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (delivery.note != null)
                Text(
                  delivery.note!,
                  style: const TextStyle(color: AppColors.muted, fontSize: 13),
                ),
              if (delivery.registeredBy != null)
                Text(
                  'por ${delivery.registeredBy}',
                  style: const TextStyle(color: AppColors.muted, fontSize: 12),
                ),
            ],
          ),
        ),
        AppChip('× ${delivery.quantity}', tone: AppChipTone.primary),
        if (delivery.canEdit)
          PopupMenuButton<String>(
            tooltip: 'Opções',
            onSelected: (value) => value == 'edit' ? onEdit() : onRemove(),
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'edit', child: Text('Editar')),
              PopupMenuItem(value: 'remove', child: Text('Remover')),
            ],
          )
        else
          const SizedBox(width: 10),
      ],
    ),
  );
}

class _CatalogSheet extends StatefulWidget {
  const _CatalogSheet({required this.catalog, this.selected});

  final List<MyCartCatalogItem> catalog;
  final MyCartCatalogItem? selected;

  @override
  State<_CatalogSheet> createState() => _CatalogSheetState();
}

class _CatalogSheetState extends State<_CatalogSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final items = widget.catalog
        .where(
          (item) =>
              query.isEmpty ||
              item.title.toLowerCase().contains(query) ||
              (item.code ?? '').toLowerCase().contains(query),
        )
        .toList(growable: false);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * .7,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: 'Buscar publicação',
                    isDense: true,
                    prefixIcon: Icon(Icons.search_rounded),
                  ),
                  onChanged: (value) => setState(() => _query = value),
                ),
              ),
              Expanded(
                child: items.isEmpty
                    ? const Center(child: Text('Nenhuma publicação encontrada'))
                    : ListView.builder(
                        itemCount: items.length,
                        itemBuilder: (context, index) {
                          final item = items[index];
                          return ListTile(
                            leading: _Cover(url: item.cover, size: 34),
                            title: Text(
                              item.title,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: item.code == null ? null : Text(item.code!),
                            trailing: item.key == widget.selected?.key
                                ? const Icon(
                                    Icons.check_circle_rounded,
                                    color: AppColors.primary,
                                  )
                                : null,
                            onTap: () => Navigator.of(context).pop(item),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditResult {
  const _EditResult(this.quantity, this.note);

  final int quantity;
  final String? note;
}

class _EditSheet extends StatefulWidget {
  const _EditSheet({required this.delivery});

  final MyCartDelivery delivery;

  @override
  State<_EditSheet> createState() => _EditSheetState();
}

class _EditSheetState extends State<_EditSheet> {
  late int _quantity = widget.delivery.quantity.clamp(1, 999);
  late final TextEditingController _note = TextEditingController(
    text: widget.delivery.note ?? '',
  );

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.delivery.title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Quantidade',
                  style: TextStyle(
                    color: AppColors.muted,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              _QuantityStepper(
                value: _quantity,
                onChanged: (value) => setState(() => _quantity = value),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            decoration: const InputDecoration(labelText: 'Observação'),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () {
              final note = _note.text.trim();
              Navigator.of(context).pop(
                _EditResult(_quantity, note.isEmpty ? null : note),
              );
            },
            child: const Text('Salvar'),
          ),
        ],
      ),
    ),
  );
}
