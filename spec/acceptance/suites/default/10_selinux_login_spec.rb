require 'spec_helper_acceptance'

test_name 'selinux_login'

describe 'selinux_login' do
  hosts.each do |host|
    let(:login_context) { 'staff_u' }
    let(:hieradata) do
      <<~EOM
        ---
        selinux::login_resources:
          "__default__":
            selinux_user: #{login_context}
            selinux_mlsrange: "s0-s0:c0.c1023"
      EOM
    end

    let(:manifest) do
      <<~EOM
        include 'selinux'
      EOM
    end

    let(:legacy_hieradata) do
      <<~EOM
        ---
        selinux::login_resources:
          "__default__":
            seuser: #{login_context}
            mls_range: "s0-s0:c0.c1023"
      EOM
    end

    let(:remove_default_hieradata) do
      <<~EOM
        ---
        selinux::login_resources:
          "__default__":
            ensure: absent
      EOM
    end

    context "on #{host}" do
      it 'applies' do
        on(host, 'rm -f /.autorelabel')
        set_hieradata_on(host, hieradata)
        apply_manifest_on(host, manifest, catch_failures: true)
      end

      it 'requests a relabel after changing __default__' do
        on(host, 'test -f /.autorelabel')
      end

      it 'is idempotent' do
        apply_manifest_on(host, manifest, catch_changes: true)
      end

      it 'is idempotent with the deprecated keys' do
        set_hieradata_on(host, legacy_hieradata)
        apply_manifest_on(host, manifest, catch_changes: true)
        set_hieradata_on(host, hieradata)
      end

      context 'after reboot' do
        it 'is idempotent' do
          host.reboot
          apply_manifest_on(host, manifest, catch_changes: true)
        end

        it 'changes the default login context' do
          vagrant_context = on(host, %(selinuxdefcon vagrant), accept_all_exit_codes: true).stdout.strip

          expect(vagrant_context).to match(%r{^#{login_context}:})
        end
      end

      context 'when removing __default__' do
        it 'refuses without force' do
          set_hieradata_on(host, remove_default_hieradata)
          result = apply_manifest_on(host, manifest, expect_failures: true)

          expect(result.stderr).to include("refusing to remove potentially unsafe entry '__default__'")
        end

        it 'removes the local mapping with force' do
          set_hieradata_on(host, remove_default_hieradata.sub('ensure: absent', "ensure: absent\n    force: true"))
          apply_manifest_on(host, manifest, catch_failures: true)

          local_logins = on(host, 'semanage login -l -C -n').stdout
          expect(local_logins).not_to match(%r{^__default__\s})
        end

        it 'is idempotent' do
          apply_manifest_on(host, manifest, catch_changes: true)
        end

        it 'leaves the policy mapping in place' do
          logins = on(host, 'semanage login -l -n').stdout
          expect(logins).to match(%r{^__default__\s+unconfined_u\s})
        end
      end
    end
  end
end
