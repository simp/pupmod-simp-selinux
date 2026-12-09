require 'spec_helper_acceptance'

test_name 'selinux class kernel enforcement'

describe 'selinux class kernel enforcement' do
  hosts.each do |host|
    let(:manifest) { "include 'selinux'" }
    # Kernel arguments of the running kernel (on EL9.3+ and EL10 too:
    # augeasproviders_grub updates the BLS entries with --update-bls-cmdline)
    let(:cmdline) do
      Hash[on(host, 'cat /proc/cmdline').output.strip.split(%r{\s+}).grep(%r{=}).map do |x|
        y = x.split('=')
        [y[0], y[1..-1].join('=')]
      end]
    end

    context 'kernel enforcing' do
      let(:hieradata) do
        {
          'selinux::ensure'         => true,
          'selinux::kernel_enforce' => true,
        }
      end

      it 'works with no errors and set selinux enforcing' do
        set_hieradata_on(host, hieradata)
        apply_manifest_on(host, manifest, catch_failures: true)

        host.reboot

        expect(cmdline['selinux']).to eq('1')
        expect(cmdline['enforcing']).to eq('1')
        expect(on(host, 'getenforce').output.strip).to eq('Enforcing')
      end

      it 'is idempotent' do
        apply_manifest_on(host, manifest, catch_changes: true)
      end
    end

    # Enabling SELinux on a host booted with selinux=0 must boot permissive and
    # relabel first. Booting the unlabeled filesystem with enforcing=1 stops
    # systemd from starting.
    context 'when enabling from selinux=0 on the kernel command line' do
      it 'disables SELinux on the kernel command line' do
        set_hieradata_on(host, { 'selinux::ensure' => false, 'selinux::kernel_enforce' => true })
        apply_manifest_on(host, manifest, catch_failures: true)
        host.reboot

        expect(cmdline['selinux']).to eq('0')
        expect(on(host, 'getenforce').output).to include('Disabled')
      end

      it 'boots permissive with a relabel when enabled' do
        set_hieradata_on(host, { 'selinux::ensure' => true, 'selinux::kernel_enforce' => true })
        apply_manifest_on(host, manifest, catch_failures: true)
        expect(on(host, 'test -f /.autorelabel', accept_all_exit_codes: true).exit_code).to eq(0)

        host.reboot

        expect(cmdline['selinux']).to eq('1')
        expect(cmdline['enforcing']).to eq('0')
        expect(on(host, 'getenforce').output).to include('Permissive')

        # The relabel ran (it removes /.autorelabel when it finishes)
        expect(on(host, 'test -f /.autorelabel', accept_all_exit_codes: true).exit_code).not_to eq(0)
      end

      it 'switches to enforcing on the next run' do
        apply_manifest_on(host, manifest, catch_failures: true)
        expect(on(host, 'getenforce').output).to include('Enforcing')
      end

      it 'is enforcing after reboot' do
        host.reboot

        expect(cmdline['enforcing']).to eq('1')
        expect(on(host, 'getenforce').output).to include('Enforcing')
      end

      it 'is idempotent' do
        apply_manifest_on(host, manifest, catch_changes: true)
      end
    end
  end
end
