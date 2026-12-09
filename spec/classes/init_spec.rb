require 'spec_helper'

describe 'selinux' do
  def mock_selinux_false_facts(os_facts)
    os_facts[:selinux] = false
    os_facts[:os][:selinux][:config_mode] = 'disabled'
    os_facts[:os][:selinux][:current_mode] = 'disabled'
    os_facts[:os][:selinux][:enabled] = false
    os_facts[:os][:selinux][:enforced] = false
    os_facts
  end

  def mock_selinux_enforcing_facts(os_facts)
    os_facts[:selinux] = true
    os_facts[:os][:selinux][:config_mode] = 'enforcing'
    os_facts[:os][:selinux][:config_policy] = 'targeted'
    os_facts[:os][:selinux][:current_mode] = 'enforcing'
    os_facts[:os][:selinux][:enabled] = true
    os_facts[:os][:selinux][:enforced] = true
    os_facts
  end

  on_supported_os.each do |os, os_facts|
    context "on #{os}" do
      let(:facts) do
        os_facts
      end

      let(:mcstrans_service) do
        (os_facts[:os][:release][:major].to_i >= 7) ? 'mcstransd' : 'mcstrans'
      end

      let(:policycoreutils_package) do
        (os_facts[:os][:release][:major].to_i >= 7) ? 'policycoreutils-restorecond' : 'policycoreutils'
      end

      context 'with default parameters' do
        it { is_expected.to compile.with_all_deps }
        it {
          is_expected.to create_file('/etc/selinux/config').with_content(<<~EOF)
            # This file controls the state of SELinux on the system.
            # SELINUX= can take one of these three values:
            # enforcing - SELinux security policy is enforced.
            # permissive - SELinux prints warnings instead of enforcing.
            # disabled - SELinux is fully disabled.
            SELINUX=enforcing
            # SELINUXTYPE= type of policy in use. Possible values are:
            # targeted - Only targeted network daemons are protected.
            # strict - Full SELinux protection.
            SELINUXTYPE=targeted
          EOF
        }
        it { is_expected.to contain_package('checkpolicy').with_ensure(%r{\A(present|installed)\Z}) }
        it { is_expected.not_to contain_package('mcstrans') }
        it { is_expected.not_to contain_service('mcstransd') }

        if os_facts[:os][:release][:major].to_i >= 7
          it { is_expected.not_to contain_package(policycoreutils_package) }
          it { is_expected.not_to create_service('restorecond') }
        else
          it { is_expected.to contain_package(policycoreutils_package).with_ensure(%r{\A(present|installed)\Z}) }
          it {
            is_expected.to create_service('restorecond').with(
              enable: true,
              ensure: 'running',
            )
          }
        end
      end

      context 'when managing mcstrans' do
        let(:params) do
          {
            manage_mcstrans_package: true,
            manage_mcstrans_service: true,
          }
        end

        it { is_expected.to contain_package('mcstrans').with_ensure(%r{\A(present|installed)\Z}) }

        it {
          is_expected.to create_service(mcstrans_service).with(
            enable: true,
            ensure: 'running',
          )
        }

        if Array(os_facts[:init_systems]).include?('systemd')
          context 'when hidepid=2 on /proc' do
            let(:facts) do
              os_facts.merge(
                {
                  simplib__mountpoints: {
                    '/proc' => {
                      'options_hash' => {
                        'hidepid' => 2,
                      },
                    },
                  },
                },
              )
            end

            it { is_expected.to create_service(mcstrans_service) }
            it { is_expected.not_to create_systemd__dropin_file('selinux_mcstransd_hidepid_add_gid') }

            context 'when gid set on /proc' do
              let(:proc_gid) do
                999
              end

              let(:facts) do
                os_facts.merge(
                  {
                    simplib__mountpoints: {
                      '/proc' => {
                        'options_hash' => {
                          'hidepid' => 2,
                          'gid' => proc_gid,
                        },
                      },
                    },
                  },
                )
              end

              it { is_expected.to create_service(mcstrans_service) }
              it do
                is_expected.to create_systemd__dropin_file('selinux_mcstransd_hidepid_add_gid.conf')
                  .with_unit("#{mcstrans_service}.service")
                  .with_content(%r{SupplementaryGroups=#{proc_gid}})
                  .that_notifies("Service[#{mcstrans_service}]")
              end
            end
          end
        end
      end

      context 'with ensure set to a non-boolean' do
        let(:params) { { ensure: 'permissive' } }

        it { is_expected.to compile.with_all_deps }
        it {
          is_expected.to create_file('/etc/selinux/config').with_content(<<~EOF)
            # This file controls the state of SELinux on the system.
            # SELINUX= can take one of these three values:
            # enforcing - SELinux security policy is enforced.
            # permissive - SELinux prints warnings instead of enforcing.
            # disabled - SELinux is fully disabled.
            SELINUX=permissive
            # SELINUXTYPE= type of policy in use. Possible values are:
            # targeted - Only targeted network daemons are protected.
            # strict - Full SELinux protection.
            SELINUXTYPE=targeted
          EOF
        }
      end

      context 'with ensure set to false and restorecond enabled' do
        let(:params) do
          {
            ensure: false,
            manage_restorecond_package: true,
            manage_restorecond_service: true,
          }
        end

        it { is_expected.to compile.with_all_deps }
        it {
          is_expected.to create_file('/etc/selinux/config').with_content(<<~EOF)
            # This file controls the state of SELinux on the system.
            # SELINUX= can take one of these three values:
            # enforcing - SELinux security policy is enforced.
            # permissive - SELinux prints warnings instead of enforcing.
            # disabled - SELinux is fully disabled.
            SELINUX=disabled
            # SELINUXTYPE= type of policy in use. Possible values are:
            # targeted - Only targeted network daemons are protected.
            # strict - Full SELinux protection.
            SELINUXTYPE=targeted
          EOF
        }

        it { is_expected.to contain_package(policycoreutils_package).with_ensure(%r{\A(present|installed)\Z}) }

        it {
          is_expected.to create_service('restorecond').with(
            enable: true,
            ensure: 'stopped',
          )
        }
      end

      context 'with mode set' do
        let(:params) { { mode: 'mls' } }

        it { is_expected.to compile.with_all_deps }
        it {
          is_expected.to create_file('/etc/selinux/config').with_content(<<~EOF)
            # This file controls the state of SELinux on the system.
            # SELINUX= can take one of these three values:
            # enforcing - SELinux security policy is enforced.
            # permissive - SELinux prints warnings instead of enforcing.
            # disabled - SELinux is fully disabled.
            SELINUX=enforcing
            # SELINUXTYPE= type of policy in use. Possible values are:
            # targeted - Only targeted network daemons are protected.
            # strict - Full SELinux protection.
            SELINUXTYPE=mls
          EOF
        }
      end

      context 'with vox_selinux::mode set' do
        let(:pre_condition) { "class { 'vox_selinux': mode => 'permissive' }" }

        it { is_expected.to compile.and_raise_error(%r{vox_selinux::config::mode is set \('permissive'\). It conflicts with the selinux class.*selinux::ensure}) }
      end

      context 'with vox_selinux::type set' do
        let(:pre_condition) { "class { 'vox_selinux': type => 'targeted' }" }

        it { is_expected.to compile.and_raise_error(%r{vox_selinux::config::type is set \('targeted'\). It conflicts with the selinux class.*selinux::mode}) }
      end

      {
        'vox_selinux::mode'         => ['permissive', 'selinux::ensure'],
        'vox_selinux::config::mode' => ['permissive', 'selinux::ensure'],
        'vox_selinux::type'         => ['mls', 'selinux::mode'],
        'vox_selinux::config::type' => ['minimum', 'selinux::mode'],
      }.each do |key, (value, replacement)|
        context "with #{key} set in Hiera" do
          let(:facts) { os_facts.merge(custom_hiera: "selinux_#{key.tr(':', '_')}") }

          it { is_expected.to compile.and_raise_error(%r{is set \('#{value}'\). It conflicts with the selinux class.*#{replacement}}) }
        end
      end

      context 'with vox_selinux declared with its other parameters' do
        let(:pre_condition) { "class { 'vox_selinux': manage_auditd_package => true }" }

        it { is_expected.to compile.with_all_deps }
      end

      context 'with manage_utils_package => false' do
        let(:params) { { manage_utils_package: false } }

        it { is_expected.not_to contain_package('checkpolicy') }
      end

      context 'when enabling SELinux on a host where it is disabled' do
        let(:facts) { mock_selinux_false_facts(Marshal.load(Marshal.dump(os_facts))) }

        context 'with ensure => enforcing' do
          let(:params) { { ensure: 'enforcing' } }

          it { is_expected.to compile.with_all_deps }
          it { is_expected.to create_file('/etc/selinux/config').with_content(%r{^SELINUX=permissive$}) }
          it { is_expected.to create_selinux_state('set_selinux_state').with(ensure: 'enforcing', autorelabel: false, relabel_on_enable: true) }
          it { is_expected.not_to create_kernel_parameter('enforcing') }
        end

        context 'with ensure => permissive' do
          let(:params) { { ensure: 'permissive' } }

          it { is_expected.to create_file('/etc/selinux/config').with_content(%r{^SELINUX=permissive$}) }
          it { is_expected.to create_selinux_state('set_selinux_state').with(autorelabel: false, relabel_on_enable: true) }
        end

        context 'with permissive_first_boot => false' do
          let(:params) { { ensure: 'enforcing', kernel_enforce: true, permissive_first_boot: false } }

          it { is_expected.to compile.with_all_deps }
          it { is_expected.to create_file('/etc/selinux/config').with_content(%r{^SELINUX=enforcing$}) }
          it { is_expected.to create_kernel_parameter('enforcing').with_value('1') }
          it { is_expected.to create_selinux_state('set_selinux_state').with(autorelabel: false, relabel_on_enable: false) }
        end

        context 'with autorelabel => true' do
          let(:params) { { ensure: 'enforcing', autorelabel: true } }

          it { is_expected.to create_selinux_state('set_selinux_state').with(autorelabel: true, relabel_on_enable: true) }
        end

        context 'with ensure => disabled' do
          let(:params) { { ensure: 'disabled' } }

          it { is_expected.to create_file('/etc/selinux/config').with_content(%r{^SELINUX=disabled$}) }
          it { is_expected.to create_selinux_state('set_selinux_state').with(autorelabel: false, relabel_on_enable: true) }
        end
      end

      context 'when SELinux is already enabled' do
        let(:facts) { mock_selinux_enforcing_facts(Marshal.load(Marshal.dump(os_facts))) }
        let(:params) { { ensure: 'enforcing', kernel_enforce: true } }

        it { is_expected.to create_file('/etc/selinux/config').with_content(%r{^SELINUX=enforcing$}) }
        it { is_expected.to create_kernel_parameter('enforcing').with_value(1) }
        it { is_expected.to create_selinux_state('set_selinux_state').with(autorelabel: false, relabel_on_enable: true) }
      end

      context 'modifying kernel state' do
        context 'no kernel enforcement' do
          it { is_expected.to compile.with_all_deps }
          it { is_expected.to create_reboot_notify('selinux') }
          it { is_expected.to create_selinux_state('set_selinux_state').that_notifies('Reboot_notify[selinux]') }
          it { is_expected.not_to create_kernel_parameter('selinux') }
          it { is_expected.not_to create_kernel_parameter('enforcing') }
        end

        context 'with kernel enforcement' do
          context 'ensure -> enforcing' do
            let(:params) do
              {
                ensure: 'enforcing',
                kernel_enforce: true,
              }
            end

            it { is_expected.to compile.with_all_deps }
            it { is_expected.to create_kernel_parameter('selinux').with_value(1).that_notifies('Reboot_notify[selinux]') }
            it { is_expected.to create_kernel_parameter('enforcing').with_value(1).that_notifies('Reboot_notify[selinux]') }
          end
          context 'enabled -> disabled' do
            let(:facts) do
              os_facts
            end
            let(:params) do
              {
                ensure: 'disabled',
                kernel_enforce: true,
              }
            end

            it { is_expected.to compile.with_all_deps }
            it { is_expected.to create_kernel_parameter('selinux').with_value(0).that_notifies('Reboot_notify[selinux]') }
            it { is_expected.not_to create_kernel_parameter('enforcing') }
          end
          context 'ensure -> false' do
            let(:facts) do
              os_facts
            end
            let(:params) do
              {
                ensure: false,
                kernel_enforce: true,
              }
            end

            it { is_expected.to compile.with_all_deps }
            it { is_expected.to create_kernel_parameter('selinux').with_value(0).that_notifies('Reboot_notify[selinux]') }
            it { is_expected.not_to create_kernel_parameter('enforcing') }
          end
          context 'ensure -> permissive' do
            let(:facts) do
              os_facts
            end
            let(:params) do
              {
                ensure: 'permissive',
                kernel_enforce: true,
              }
            end

            it { is_expected.to compile.with_all_deps }
            it { is_expected.to create_kernel_parameter('selinux').with_value(1).that_notifies('Reboot_notify[selinux]') }
            it { is_expected.to create_kernel_parameter('enforcing').with_value(0).that_notifies('Reboot_notify[selinux]') }
          end

          context 'ensure -> disabled' do
            let(:facts) do
              os_facts = os_facts.dup
              os_facts = mock_selinux_false_facts(os_facts)
              os_facts
            end
            let(:params) do
              {
                ensure: 'disabled',
                kernel_enforce: true,
              }
            end

            it { is_expected.to compile.with_all_deps }
            it { is_expected.to create_kernel_parameter('selinux').with_value(0).that_notifies('Reboot_notify[selinux]') }
            it { is_expected.not_to create_kernel_parameter('enforcing') }
          end
          context 'ensure -> enforcing' do
            let(:facts) do
              os_facts = os_facts.dup
              os_facts = mock_selinux_false_facts(os_facts)
              os_facts = mock_selinux_false_facts(os_facts)
              os_facts
            end
            let(:params) do
              {
                ensure: 'enforcing',
                kernel_enforce: true,
              }
            end

            # The filesystem is unlabeled, so the first boot must be permissive
            it { is_expected.to compile.with_all_deps }
            it { is_expected.to create_kernel_parameter('selinux').with_value(1).that_notifies('Reboot_notify[selinux]') }
            it { is_expected.to create_kernel_parameter('enforcing').with_value(0).that_notifies('Reboot_notify[selinux]') }
            it { is_expected.to create_file('/etc/selinux/config').with_content(%r{^SELINUX=permissive$}) }
            it { is_expected.to create_selinux_state('set_selinux_state').with(ensure: 'enforcing', autorelabel: false, relabel_on_enable: true) }
          end
          context 'ensure -> true' do
            let(:facts) do
              os_facts = os_facts.dup
              os_facts = mock_selinux_false_facts(os_facts)
              os_facts
            end
            let(:params) do
              {
                ensure: true,
                kernel_enforce: true,
              }
            end

            it { is_expected.to compile.with_all_deps }
            it { is_expected.to create_kernel_parameter('selinux').with_value(1).that_notifies('Reboot_notify[selinux]') }
            it { is_expected.to create_kernel_parameter('enforcing').with_value(0).that_notifies('Reboot_notify[selinux]') }
            it { is_expected.to create_file('/etc/selinux/config').with_content(%r{^SELINUX=permissive$}) }
            it { is_expected.to create_selinux_state('set_selinux_state').with(autorelabel: false, relabel_on_enable: true) }
          end
          context 'ensure -> permissive' do
            let(:facts) do
              os_facts = os_facts.dup
              os_facts = mock_selinux_false_facts(os_facts)
              os_facts
            end
            let(:params) do
              {
                ensure: 'permissive',
                kernel_enforce: true,
              }
            end

            it { is_expected.to compile.with_all_deps }
            it { is_expected.to create_kernel_parameter('selinux').with_value(1).that_notifies('Reboot_notify[selinux]') }
            it { is_expected.to create_kernel_parameter('enforcing').with_value(0).that_notifies('Reboot_notify[selinux]') }
          end
          context 'with vox_selinux::boolean resources' do
            let(:facts) do
              os_facts = os_facts.dup
              os_facts[:selinux] = true
              os_facts
            end
            let(:params) do
              {
                ensure: 'enforcing',
                kernel_enforce: true,
              }
            end
            let(:pre_condition) do
              <<~END
                vox_selinux::boolean { 'use_nfs_home_dirs': }
              END
            end

            it { is_expected.to compile.with_all_deps }
          end
        end
      end

      context 'with login_resources set' do
        let(:params) do
          {
            login_resources: {
              '__default__' => {
                'selinux_user'     => 'user_u',
                'selinux_mlsrange' => 's0',
              },
              '%admins' => {
                'selinux_user' => 'staff_u',
              },
              'olduser' => {
                'ensure' => 'absent',
              },
            },
          }
        end

        context 'when selinux disabled' do
          let(:facts) do
            os_facts = Marshal.load(Marshal.dump(super()))
            os_facts[:os][:selinux][:current_mode] = 'disabled'
            os_facts
          end

          it { is_expected.to compile.with_all_deps }
          it { is_expected.not_to contain_selinux__login('__default__') }
          it { is_expected.not_to contain_vox_selinux__login('selinux::login __default__') }
        end

        context 'when selinux is not disabled' do
          let(:facts) do
            os_facts = os_facts.dup
            os_facts = mock_selinux_enforcing_facts(os_facts)
            os_facts
          end

          it { is_expected.to compile.with_all_deps }
          it {
            is_expected.to contain_vox_selinux__login('selinux::login __default__').with(
              ensure: 'present',
              selinux_login_name: '__default__',
              selinux_user: 'user_u',
              selinux_mlsrange: 's0',
            )
          }
          it {
            is_expected.to contain_exec('selinux::login __default__ autorelabel')
              .with_refreshonly(true)
              .that_subscribes_to('Vox_selinux::Login[selinux::login __default__]')
          }
          it { is_expected.to contain_selinux_login('__default__').with_selinux_user('user_u') }

          it {
            is_expected.to contain_vox_selinux__login('selinux::login %admins').with(
              ensure: 'present',
              selinux_login_name: '%admins',
              selinux_user: 'staff_u',
              selinux_mlsrange: nil,
            )
          }
          it { is_expected.not_to contain_exec('selinux::login %admins autorelabel') }

          it {
            is_expected.to contain_exec('selinux::login olduser remove').with(
              command: 'semanage login -d olduser',
              onlyif: "semanage login -l -C -n | awk '{ print $1 }' | grep -qxF -- olduser",
            )
          }
          it { is_expected.not_to contain_selinux_login('olduser') }
          it { is_expected.not_to contain_vox_selinux__login('selinux::login olduser') }
        end

        context 'with the deprecated selinux_login keys' do
          let(:facts) { mock_selinux_enforcing_facts(Marshal.load(Marshal.dump(os_facts))) }
          let(:params) do
            {
              login_resources: {
                'vagrant' => {
                  'seuser'    => 'staff_u',
                  'mls_range' => 's0-s0:c0.c1023',
                },
              },
            }
          end

          it { is_expected.to compile.with_all_deps }
          it {
            is_expected.to contain_vox_selinux__login('selinux::login vagrant').with(
              selinux_login_name: 'vagrant',
              selinux_user: 'staff_u',
              selinux_mlsrange: 's0-s0:c0.c1023',
            )
          }
        end

        context 'with both the deprecated and new keys' do
          let(:facts) { mock_selinux_enforcing_facts(Marshal.load(Marshal.dump(os_facts))) }
          let(:params) do
            {
              login_resources: {
                'vagrant' => {
                  'seuser'           => 'user_u',
                  'selinux_user'     => 'staff_u',
                  'mls_range'        => 's0',
                  'selinux_mlsrange' => 's0-s0:c0.c1023',
                },
              },
            }
          end

          it { is_expected.to compile.with_all_deps }
          it {
            is_expected.to contain_vox_selinux__login('selinux::login vagrant').with(
              selinux_user: 'staff_u',
              selinux_mlsrange: 's0-s0:c0.c1023',
            )
          }
        end

        context 'without an SELinux user' do
          let(:facts) { mock_selinux_enforcing_facts(Marshal.load(Marshal.dump(os_facts))) }
          let(:params) do
            { login_resources: { 'vagrant' => { 'selinux_mlsrange' => 's0' } } }
          end

          it { is_expected.to compile.and_raise_error(%r{'selinux_user' is required}) }
        end

        context 'with an unknown key' do
          let(:facts) { mock_selinux_enforcing_facts(Marshal.load(Marshal.dump(os_facts))) }
          let(:params) do
            { login_resources: { 'vagrant' => { 'selinux_usr' => 'staff_u' } } }
          end

          it { is_expected.to compile.and_raise_error(%r{unrecognized key 'selinux_usr'}) }
        end

        context 'when removing __default__' do
          let(:facts) { mock_selinux_enforcing_facts(Marshal.load(Marshal.dump(os_facts))) }

          context 'without force' do
            let(:params) { { login_resources: { '__default__' => { 'ensure' => 'absent' } } } }

            it { is_expected.to compile.and_raise_error(%r{refusing to remove potentially unsafe entry}) }
          end

          context 'with force' do
            let(:params) { { login_resources: { '__default__' => { 'ensure' => 'absent', 'force' => true } } } }

            it { is_expected.to contain_exec('selinux::login __default__ remove') }
            it {
              is_expected.to contain_exec('selinux::login __default__ autorelabel')
                .that_subscribes_to('Exec[selinux::login __default__ remove]')
            }
          end
        end
      end
    end
  end
end
