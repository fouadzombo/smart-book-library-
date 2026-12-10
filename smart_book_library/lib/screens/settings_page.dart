import 'package:flutter/material.dart';

import '../services/store.dart';
import 'colors_page.dart';
import '../strings.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final email = store.user?.email;
        String syncText = '';
        if (store.syncing) {
          syncText = '...';
        } else if (store.syncMessage == 'ok') {
          syncText = tr(context, 'synced');
        } else if (store.syncMessage.isNotEmpty) {
          syncText = '${tr(context, 'sync_failed')}\n${store.syncMessage}';
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(tr(context, 'account'),
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(email ?? tr(context, 'local_only')),
            const SizedBox(height: 8),
            if (email != null) ...[
              Row(children: [
                FilledButton.icon(
                  onPressed: store.syncing ? null : store.sync,
                  icon: const Icon(Icons.sync),
                  label: Text(tr(context, 'sync_now')),
                ),
                const SizedBox(width: 12),
                OutlinedButton(
                  onPressed: store.signOut,
                  child: Text(tr(context, 'sign_out')),
                ),
              ]),
              if (syncText.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(syncText),
                ),
            ] else
              OutlinedButton(
                onPressed: () => store.setLocalOnly(false),
                child: Text(tr(context, 'sign_in')),
              ),
            const Divider(height: 32),
            Text(tr(context, 'language_setting'),
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'ar', label: Text('العربية')),
                ButtonSegment(value: 'fr', label: Text('Français')),
                ButtonSegment(value: 'en', label: Text('English')),
              ],
              selected: {store.lang},
              onSelectionChanged: (s) => store.setLang(s.first),
            ),
            const SizedBox(height: 24),
            Text(tr(context, 'theme'),
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: [
                ButtonSegment(
                    value: 'light', label: Text(tr(context, 'light'))),
                ButtonSegment(value: 'dark', label: Text(tr(context, 'dark'))),
                ButtonSegment(
                    value: 'system', label: Text(tr(context, 'system'))),
              ],
              selected: {store.theme},
              onSelectionChanged: (s) => store.setTheme(s.first),
            ),
            const SizedBox(height: 16),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.palette_outlined),
              title: Text(tr(context, 'customize_colors')),
              subtitle: Text(tr(context, 'customize_colors_hint')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ColorsPage()),
              ),
            ),
          ],
        );
      },
    );
  }
}
