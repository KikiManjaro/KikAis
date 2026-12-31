import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';

import '../decoder_page.dart';
import '../reception_page.dart';
import '../send_page.dart';
import '../target_config.dart';

class MiniRuntime {
  final ReceptionPageState? Function() reception;
  final SendPageState? Function() send;
  final DecoderPageState? Function() decoder;
  final ValueListenable<bool> receptionRunning;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onExpand;
  final VoidCallback onOpenPalette;
  final VoidCallback onAddSource;
  final VoidCallback onAddDestination;
  final void Function(TargetConfig target)? onEditDestination;
  final Widget Function(int type)? editorBuilder;
  final VoidCallback? onCheckUpdates;
  final VoidCallback? onOpenBackup;
  final VoidCallback? onOpenAbout;
  final VoidCallback? onOpenChangelog;
  final VoidCallback? onHideToTray;

  const MiniRuntime({
    required this.reception,
    required this.send,
    required this.decoder,
    required this.receptionRunning,
    required this.onSelectTab,
    required this.onExpand,
    required this.onOpenPalette,
    required this.onAddSource,
    required this.onAddDestination,
    this.onEditDestination,
    this.editorBuilder,
    this.onCheckUpdates,
    this.onOpenBackup,
    this.onOpenAbout,
    this.onOpenChangelog,
    this.onHideToTray,
  });
}
