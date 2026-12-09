import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/features/ceshi/ceshi_service.dart';
import 'package:fl_clash/features/form/form.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The ceshi account login sheet, opened from the tools settings section:
/// it authenticates against the ceshi web backend and imports the
/// account's personal subscription link as a url profile, so each user
/// pulls their own subscription.
class CeshiLoginForm extends ConsumerStatefulWidget {
  const CeshiLoginForm({super.key});

  @override
  ConsumerState<CeshiLoginForm> createState() => _CeshiLoginFormState();
}

class _CeshiLoginFormState extends ConsumerState<CeshiLoginForm> {
  late final TextEditingController _baseUrlController;
  late final TextEditingController _tgidController;
  late final TextEditingController _passwordController;

  bool _controllersReady = false;
  bool _attempted = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_initControllers());
  }

  Future<void> _initControllers() async {
    final baseUrl = await preferences.getString(ceshiBaseUrlKey);
    final tgid = await preferences.getString(ceshiTgidKey);
    if (!mounted) {
      return;
    }
    _baseUrlController = TextEditingController(
      text: baseUrl ?? 'https://web.995677.xyz',
    );
    _tgidController = TextEditingController(text: tgid ?? '');
    _passwordController = TextEditingController();
    for (final controller in [
      _baseUrlController,
      _tgidController,
      _passwordController,
    ]) {
      controller.addListener(_notifyIfRelevant);
    }
    _controllersReady = true;
    setState(() {});
  }

  void _notifyIfRelevant() {
    if (_attempted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    if (_controllersReady) {
      _baseUrlController.removeListener(_notifyIfRelevant);
      _baseUrlController.dispose();
      _tgidController.removeListener(_notifyIfRelevant);
      _tgidController.dispose();
      _passwordController.removeListener(_notifyIfRelevant);
      _passwordController.dispose();
    }
    super.dispose();
  }

  ({String message, _Field field})? _issue(AppLocalizations appLocalizations) {
    final baseUrl = _baseUrlController.text.trim();
    if (baseUrl.isEmpty || !baseUrl.isUrl) {
      return (
        message: baseUrl.isEmpty
            ? appLocalizations.emptyTip(appLocalizations.ceshiBaseUrl)
            : appLocalizations.urlTip(appLocalizations.ceshiBaseUrl),
        field: _Field.baseUrl,
      );
    }
    if (_tgidController.text.trim().isEmpty) {
      return (
        message: appLocalizations.emptyTip(appLocalizations.ceshiTgid),
        field: _Field.tgid,
      );
    }
    if (_passwordController.text.isEmpty) {
      return (
        message: appLocalizations.emptyTip(appLocalizations.ceshiPassword),
        field: _Field.password,
      );
    }
    return null;
  }

  Future<void> _handleSubmit() async {
    if (!_controllersReady) {
      return;
    }
    final issue = _issue(currentAppLocalizations);
    if (issue != null) {
      setState(() {
        _attempted = true;
      });
      return;
    }
    final baseUrl = _baseUrlController.text.trim();
    final tgid = _tgidController.text.trim();
    final password = _passwordController.text;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final account = await CeshiService().login(
        baseUrl: baseUrl,
        tgid: tgid,
        password: password,
      );
      await preferences.setString(ceshiBaseUrlKey, baseUrl);
      await preferences.setString(ceshiTgidKey, tgid);
      final appLocalizations = currentAppLocalizations;
      await globalState.loadingRun(
        tag: LoadingTag.profiles,
        () => ref
            .read(profilesActionProvider.notifier)
            .addProfileFromLink(account.subscriptionUrl, label: 'ceshi-$tgid'),
        title: appLocalizations.addProfile,
      );
      if (!mounted) {
        return;
      }
      _passwordController.clear();
      dialogs.showBanner(appLocalizations.ceshiProfileImported);
    } on CeshiLoginException catch (exception) {
      if (!mounted) return;
      setState(() => _error = exception.message);
    } catch (error) {
      if (!mounted) return;
      final appLocalizations = currentAppLocalizations;
      setState(() => _error = userFacingErrorMessage(error, appLocalizations));
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    if (!_controllersReady) {
      return const SizedBox.shrink();
    }
    final issue = _attempted ? _issue(appLocalizations) : null;
    return FormPage(
      title: appLocalizations.ceshiLogin,
      saveLabel: appLocalizations.submit,
      onSave: _handleSubmit,
      error: issue?.message ?? _error,
      saving: _saving,
      children: [
        generateSection(
          title: appLocalizations.ceshiAccountSection,
          items: [
            FormRow(
              title: appLocalizations.ceshiBaseUrl,
              invalid: issue?.field == _Field.baseUrl,
              trailing: FormRowTextField(
                controller: _baseUrlController,
                hintText: appLocalizations.required,
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.next,
                autocorrect: false,
                inputFormatters: TextInputLimits.limit(TextInputLimits.url),
                onChanged: (_) {},
              ),
            ),
            FormRow(
              title: appLocalizations.ceshiTgid,
              invalid: issue?.field == _Field.tgid,
              trailing: FormRowTextField(
                controller: _tgidController,
                hintText: appLocalizations.ceshiTgid,
                textInputAction: TextInputAction.next,
                autocorrect: false,
                inputFormatters: TextInputLimits.limit(
                  TextInputLimits.userName,
                ),
                onChanged: (_) {},
              ),
            ),
            FormRow(
              title: appLocalizations.ceshiPassword,
              invalid: issue?.field == _Field.password,
              trailing: FormRowSecretTextField(
                controller: _passwordController,
                hintText: appLocalizations.required,
                textInputAction: TextInputAction.done,
                inputFormatters: TextInputLimits.limit(
                  TextInputLimits.password,
                ),
                onChanged: (_) {},
                onFieldSubmitted: (_) => _handleSubmit(),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

enum _Field { baseUrl, tgid, password }
