import 'dart:async';

import 'package:flutter/material.dart';

import 'store.dart';
import 'theme.dart';

/// The app's state, for every screen.
class StoreScope extends InheritedNotifier<Store> {
  const StoreScope({super.key, required Store store, required super.child}) : super(notifier: store);
  static Store of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<StoreScope>()!.notifier!;
}

extension StoreContext on BuildContext {
  Store get store => StoreScope.of(this);
}

/// Something to tap: a rounded box with a ripple, and a name for screen readers.
class Tap extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final String? label;
  final double radius;
  final Color? color, border;
  final EdgeInsetsGeometry padding;
  final double? width, height;
  final double borderWidth;
  final bool? selected;
  const Tap({super.key, required this.child, required this.onTap, this.label, this.radius = 12, this.color,
      this.border, this.padding = EdgeInsets.zero, this.width, this.height, this.borderWidth = 1, this.selected});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true, enabled: onTap != null, label: label, selected: selected, excludeSemantics: label != null,
        onTap: label != null ? onTap : null,
        child: Material(
          color: color ?? Colors.transparent,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radius),
              side: border == null ? BorderSide.none : BorderSide(color: border!, width: borderWidth)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(width: width, height: height, child: Padding(padding: padding, child: child)),
          ),
        ),
      );
}

class RoundBtn extends StatelessWidget {
  final String icon, label;
  final VoidCallback? onTap;
  final double size, iconSize, radius;
  final Color? color, iconColor, border;
  final Widget? child;
  const RoundBtn(this.icon, {super.key, required this.label, required this.onTap, this.size = 50,
      this.iconSize = 19, this.radius = 100, this.color, this.iconColor, this.border, this.child});
  @override
  Widget build(BuildContext context) => Tooltip(
        message: label, excludeFromSemantics: true,
        child: Tap(
          label: label, onTap: onTap, radius: radius, width: size, height: size,
          color: color ?? context.c.surface2, border: border ?? context.c.border,
          child: Center(child: child ?? TsIcon(icon, size: iconSize, color: iconColor ?? context.c.text)),
        ),
      );
}

class CardBox extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  const CardBox({super.key, required this.child, this.padding = const EdgeInsets.all(18)});
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity, padding: padding,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: context.c.surface, borderRadius: BorderRadius.circular(18),
            border: Border.all(color: context.c.border)),
        child: child,
      );
}

class CardTitle extends StatelessWidget {
  final String text;
  const CardTitle(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Text(text.toUpperCase(),
      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 1, color: context.c.faint));
}

/// The buttons at the bottom of sheets and forms.
class SheetBtn extends StatelessWidget {
  final String text;
  final VoidCallback? onTap;
  final bool main, danger;
  const SheetBtn(this.text, {super.key, required this.onTap, this.main = false, this.danger = false});
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Tap(
      onTap: onTap, color: main ? c.accent : c.surface2, border: main ? c.accent : c.border,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Text(text, style: TextStyle(fontWeight: FontWeight.w700,
          color: main ? c.onAccent : danger ? c.heart : c.dim)),
    );
  }
}

class Spinner extends StatelessWidget {
  final double size;
  const Spinner({super.key, this.size = 22});
  @override
  Widget build(BuildContext context) => SizedBox(width: size, height: size,
      child: CircularProgressIndicator(strokeWidth: 3, color: context.c.accent, backgroundColor: context.c.surface2));
}

/// Opens from the bottom on a phone, in the middle on a tablet.
Future<T?> showSheet<T>(BuildContext context, WidgetBuilder builder) {
  final c = context.c, wide = MediaQuery.sizeOf(context).width >= 600;
  if (wide) {
    return showDialog<T>(context: context, builder: (ctx) => Dialog(
      backgroundColor: c.surface, insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: BorderSide(color: c.border)),
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460),
          child: SingleChildScrollView(padding: const EdgeInsets.all(22), child: builder(ctx))),
    ));
  }
  return showModalBottomSheet<T>(
    context: context, isScrollControlled: true, useSafeArea: true, backgroundColor: c.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (ctx) => SafeArea(top: false, child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: SingleChildScrollView(padding: const EdgeInsets.all(22), child: builder(ctx)))),
  );
}

class SheetHead extends StatelessWidget {
  final String title, text;
  const SheetHead(this.title, this.text, {super.key});
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Semantics(header: true, child: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
        if (text.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4),
            child: Text(text, style: TextStyle(fontSize: 14, height: 1.4, color: context.c.dim))),
        const SizedBox(height: 16),
      ]);
}

/// Redraws every [every] while on screen.
class Ticking extends StatefulWidget {
  final Duration every;
  final WidgetBuilder builder;
  const Ticking({super.key, required this.every, required this.builder});
  @override
  State<Ticking> createState() => _TickingState();
}
class _TickingState extends State<Ticking> {
  late final Timer _t = Timer.periodic(widget.every, (_) { if (mounted) setState(() {}); });
  @override
  void initState() { super.initState(); _t; }
  @override
  void dispose() { _t.cancel(); super.dispose(); }
  @override
  Widget build(BuildContext context) => widget.builder(context);
}

/// The short messages at the bottom, above every sheet and dialog.
class Toasts extends StatelessWidget {
  final Store store;
  final Widget child;
  const Toasts({super.key, required this.store, required this.child});
  @override
  Widget build(BuildContext context) => Stack(children: [
        child,
        Positioned(
          left: 16, right: 16,
          bottom: MediaQuery.viewInsetsOf(context).bottom + MediaQuery.paddingOf(context).bottom + 96,
          child: IgnorePointer(child: ListenableBuilder(listenable: store, builder: (context, _) {
            final m = store.message, c = context.c;
            return AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: m == null ? const SizedBox.shrink() : Center(key: ValueKey(m.no), child: Semantics(liveRegion: true, child: Material(
                color: c.surface2, elevation: 8,
                shape: StadiumBorder(side: BorderSide(color: m.error ? c.red : c.border)),
                child: Padding(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    child: Text(m.text, textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: c.text))),
              ))),
            );
          })),
        ),
      ]);
}
