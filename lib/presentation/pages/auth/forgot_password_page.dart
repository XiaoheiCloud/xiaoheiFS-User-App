import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/input_limits.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/common/app_button.dart';
import '../../widgets/common/app_input.dart';
import 'auth_panel.dart';

class ForgotPasswordPage extends ConsumerStatefulWidget {
  const ForgotPasswordPage({super.key});

  @override
  ConsumerState<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends ConsumerState<ForgotPasswordPage> {
  int _step = 1;
  bool _loading = false;
  bool _sending = false;

  final _accountController = TextEditingController();
  final _codeController = TextEditingController();
  final _phoneFullController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  List<String> _channels = const [];
  String _channel = 'email';
  String _maskedPhone = '';
  bool _smsRequiresPhoneFull = false;
  String _resetTicket = '';

  @override
  void dispose() {
    _accountController.dispose();
    _codeController.dispose();
    _phoneFullController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _loadOptions() async {
    final account = _accountController.text.trim();
    if (account.isEmpty) {
      _showError('请输入账户名/邮箱/手机号');
      return;
    }
    if (account.runes.length > InputLimits.email) {
      _showError('输入长度不能超过 ${InputLimits.email} 个字符');
      return;
    }

    setState(() {
      _loading = true;
    });

    try {
      final data = await ref
          .read(authRepositoryProvider)
          .getPasswordResetOptions(account);
      final channelsRaw = data['channels'];
      final list = channelsRaw is List
          ? channelsRaw.map((e) => e.toString().toLowerCase()).toList()
          : <String>[];
      if (list.isEmpty) {
        _showError('当前账号未绑定可用的找回方式');
        return;
      }

      setState(() {
        _channels = list;
        _channel = list.first;
        _maskedPhone = (data['masked_phone'] ?? '').toString();
        _smsRequiresPhoneFull = data['sms_requires_phone_full'] == true;
        _codeController.clear();
        _phoneFullController.clear();
        _step = 2;
      });
    } catch (e) {
      _showError(e.toString().replaceAll('Exception: ', '').trim());
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Future<void> _sendCode() async {
    if (_sending) return;

    if (_channel == 'sms' && _smsRequiresPhoneFull) {
      final phoneFull = _phoneFullController.text.trim();
      if (phoneFull.isEmpty) {
        _showError('请输入完整手机号');
        return;
      }
      if (!RegExp(r'^[0-9+\-\s]{6,20}$').hasMatch(phoneFull)) {
        _showError('请输入有效手机号');
        return;
      }
    }

    setState(() {
      _sending = true;
    });

    try {
      await ref.read(authRepositoryProvider).sendPasswordResetCode({
        'account': _accountController.text.trim(),
        'channel': _channel,
        if (_channel == 'sms' && _smsRequiresPhoneFull)
          'phone_full': _phoneFullController.text.trim(),
      });
      _showSuccess('验证码已发送');
    } catch (e) {
      _showError(e.toString().replaceAll('Exception: ', '').trim());
    } finally {
      if (mounted) {
        setState(() {
          _sending = false;
        });
      }
    }
  }

  Future<void> _verifyCode() async {
    final code = _codeController.text.trim();
    if (code.isEmpty) {
      _showError('请输入验证码');
      return;
    }
    if (code.length < 4 || code.length > 12) {
      _showError('验证码长度应为 4-12 位');
      return;
    }

    setState(() {
      _loading = true;
    });

    try {
      final data = await ref
          .read(authRepositoryProvider)
          .verifyPasswordResetCode({
            'account': _accountController.text.trim(),
            'channel': _channel,
            'code': code,
          });
      final ticket = (data['reset_ticket'] ?? '').toString();
      if (ticket.isEmpty) {
        _showError('获取重置票据失败');
        return;
      }
      setState(() {
        _resetTicket = ticket;
        _step = 3;
      });
    } catch (e) {
      _showError(e.toString().replaceAll('Exception: ', '').trim());
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Future<void> _submitReset() async {
    final newPassword = _newPasswordController.text;
    final confirmPassword = _confirmPasswordController.text;

    if (newPassword.isEmpty) {
      _showError('请输入新密码');
      return;
    }
    if (newPassword.length < 6 || newPassword.length > InputLimits.password) {
      _showError('密码长度应为 6-${InputLimits.password} 位');
      return;
    }
    if (confirmPassword != newPassword) {
      _showError('两次输入密码不一致');
      return;
    }

    setState(() {
      _loading = true;
    });

    try {
      await ref.read(authRepositoryProvider).confirmPasswordReset({
        'reset_ticket': _resetTicket,
        'new_password': newPassword,
      });
      if (!mounted) return;
      _showSuccess('密码重置成功，请登录');
      context.go('/login');
    } catch (e) {
      _showError(e.toString().replaceAll('Exception: ', '').trim());
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthPanel(
      title: '重置登录密码',
      description: '请先验证账号身份，再设置新密码',
      children: [
        Row(
          children: [
            for (int i = 1; i <= 3; i++) ...[
              if (i > 1)
                const Expanded(child: Divider(indent: 6, endIndent: 6)),
              CircleAvatar(
                radius: 11,
                backgroundColor: i <= _step
                    ? AppColors.primary
                    : AppColors.gray200,
                foregroundColor: i <= _step ? Colors.white : AppColors.gray500,
                child: Text('$i', style: const TextStyle(fontSize: 12)),
              ),
              const SizedBox(width: 5),
              Text(
                ['账号', '验证', '新密码'][i - 1],
                style: TextStyle(
                  color: i <= _step ? AppColors.primary : AppColors.gray500,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 18),
        if (_step == 1) _buildStepOne(),
        if (_step == 2) _buildStepTwo(MediaQuery.sizeOf(context).width < 430),
        if (_step == 3) _buildStepThree(),
        const SizedBox(height: 10),
        TextButton(
          onPressed: () => context.go('/login'),
          child: const Text('返回登录'),
        ),
      ],
    );
  }

  Widget _buildStepOne() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppInput(
          hint: '请输入用户名、邮箱或手机号',
          prefixIcon: const Icon(Icons.person_outline),
          controller: _accountController,
          maxLength: InputLimits.email,
        ),
        const SizedBox(height: 12),
        AccessSubmit('下一步', _loadOptions, _loading),
      ],
    );
  }

  Widget _buildStepTwo(bool compact) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '重置方式',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        _buildResetChannelTabs(),
        const SizedBox(height: 20),
        if (_channel == 'sms' && _smsRequiresPhoneFull) ...[
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(2),
              border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
            child: Text(
              '您的手机号是${_maskedPhone.isEmpty ? '已绑定号码' : _maskedPhone}，请补全后发送验证码',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurface,
                height: 1.35,
              ),
            ),
          ),
          const SizedBox(height: 10),
          AppInput(
            label: '完整手机号（用于校验）',
            controller: _phoneFullController,
            maxLength: InputLimits.phone,
            keyboardType: TextInputType.phone,
          ),
        ],
        const SizedBox(height: 10),
        AppInput(label: '验证码', controller: _codeController, maxLength: 12),
        const SizedBox(height: 12),
        if (compact) ...[
          AppButton(
            text: _channel == 'email' ? '发送邮箱验证码' : '发送短信验证码',
            onPressed: _sendCode,
            isOutlined: true,
            isLoading: _sending,
          ),
          const SizedBox(height: 10),
          AppButton(text: '验证并继续', onPressed: _verifyCode, isLoading: _loading),
        ] else
          Row(
            children: [
              Expanded(
                child: AppButton(
                  text: _channel == 'email' ? '发送邮箱验证码' : '发送短信验证码',
                  onPressed: _sendCode,
                  isOutlined: true,
                  isLoading: _sending,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppButton(
                  text: '验证并继续',
                  onPressed: _verifyCode,
                  isLoading: _loading,
                ),
              ),
            ],
          ),
      ],
    );
  }

  Widget _buildResetChannelTabs() {
    final cs = Theme.of(context).colorScheme;
    final isLight = cs.brightness == Brightness.light;
    final hasEmail = _channels.contains('email');
    final hasSms = _channels.contains('sms');

    final children = <String, Widget>{};
    if (hasEmail) {
      children['email'] = const Padding(
        padding: EdgeInsets.symmetric(vertical: 6, horizontal: 14),
        child: Text(
          '邮箱',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      );
    }
    if (hasSms) {
      children['sms'] = const Padding(
        padding: EdgeInsets.symmetric(vertical: 6, horizontal: 14),
        child: Text(
          '手机号',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      );
    }

    return Theme(
      data: Theme.of(context).copyWith(
        cupertinoOverrideTheme: CupertinoThemeData(
          primaryColor: cs.primary,
          barBackgroundColor: isLight
              ? const Color(0xFFF2F4F7)
              : AppColors.gray800,
        ),
      ),
      child: CupertinoSlidingSegmentedControl<String>(
        groupValue: _channel,
        children: children,
        thumbColor: isLight ? const Color(0xFFDCEBFF) : cs.primary,
        backgroundColor: isLight ? const Color(0xFFF2F4F7) : AppColors.gray800,
        onValueChanged: (value) {
          if (value == null || value == _channel) return;
          setState(() {
            _channel = value;
          });
        },
      ),
    );
  }

  Widget _buildStepThree() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppInput(
          label: '新密码',
          controller: _newPasswordController,
          obscureText: true,
          maxLength: InputLimits.password,
        ),
        const SizedBox(height: 10),
        AppInput(
          label: '确认密码',
          controller: _confirmPasswordController,
          obscureText: true,
          maxLength: InputLimits.password,
        ),
        const SizedBox(height: 12),
        AppButton(text: '重置密码', onPressed: _submitReset, isLoading: _loading),
      ],
    );
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), backgroundColor: AppColors.danger),
      );
  }

  void _showSuccess(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), backgroundColor: AppColors.success),
      );
  }
}
