require 'spec_helper'

describe Puppet::Type.type(:selinux_state).provider(:selinux_state) do
  let(:resource) do
    Puppet::Type.type(:selinux_state).new(
      name: 'set_selinux_state',
      autorelabel: true,
    )
  end
  let(:provider) do
    Puppet::Type.type(:selinux_state).provider(:selinux_state).new(resource)
  end

  describe 'relabel?' do
    context 'enforcing -> enforcing' do
      it 'does not need relabeling' do
        allow(provider).to receive(:ensure).and_return 'enforcing'
        expect(provider.relabel?('enforcing')).to be_falsey
      end
    end

    context 'enforcing -> permissive' do
      it 'does not need relabeling' do
        allow(provider).to receive(:ensure).and_return 'enforcing'
        expect(provider.relabel?('permissive')).to be_falsey
      end
    end

    context 'enforcing -> disabled' do
      it 'does not need relabeling' do
        allow(provider).to receive(:ensure).and_return 'enforcing'
        expect(provider.relabel?('disabled')).to be_falsey
      end
    end

    context 'permissive -> enforcing' do
      it 'needs relabeling' do
        allow(provider).to receive(:ensure).and_return 'permissive'
        expect(provider.relabel?('enforcing')).to be_truthy
      end
    end

    context 'permissive -> permissive' do
      it 'does not need relabeling' do
        allow(provider).to receive(:ensure).and_return 'permissive'
        expect(provider.relabel?('permissive')).to be_falsey
      end
    end

    context 'permissive -> disabled' do
      it 'does not need relabeling' do
        allow(provider).to receive(:ensure).and_return 'permissive'
        expect(provider.relabel?('disabled')).to be_falsey
      end
    end

    context 'disabled -> enforcing' do
      it 'needs relabeling' do
        allow(provider).to receive(:ensure).and_return 'disabled'
        expect(provider.relabel?('enforcing')).to be_truthy
      end
    end

    context 'disabled -> permissive' do
      it 'needs relabeling' do
        allow(provider).to receive(:ensure).and_return 'disabled'
        expect(provider.relabel?('permissive')).to be_truthy
      end
    end

    context 'disabled -> disabled' do
      it 'does not need relabeling' do
        allow(provider).to receive(:ensure).and_return 'disabled'
        expect(provider.relabel?('disabled')).to be_falsey
      end
    end
  end

  describe 'enabling?' do
    it 'is true from disabled to enforcing or permissive' do
      allow(provider).to receive(:ensure).and_return 'disabled'
      expect(provider.enabling?('enforcing')).to be true
      expect(provider.enabling?('permissive')).to be true
      expect(provider.enabling?('disabled')).to be false
    end

    it 'is false once SELinux is enabled' do
      allow(provider).to receive(:ensure).and_return 'permissive'
      expect(provider.enabling?('enforcing')).to be false
    end
  end

  describe 'ensure=' do
    def provider_for(**params)
      Puppet::Type.type(:selinux_state).provider(:selinux_state).new(
        Puppet::Type.type(:selinux_state).new(name: 'set_selinux_state', **params),
      )
    end

    before(:each) do
      allow(File).to receive(:exist?).and_call_original
      allow(File).to receive(:exist?).with('/.autorelabel').and_return(false)
    end

    context 'when SELinux is disabled' do
      before(:each) { allow(Facter).to receive(:value).with(:selinux).and_return(false) }

      it 'requests a relabel when enabling, even with autorelabel => false' do
        p = provider_for(autorelabel: false)
        expect(p).to receive(:touch).with('/.autorelabel')
        p.ensure = :enforcing
      end

      it 'does not request a relabel with relabel_on_enable => false and autorelabel => false' do
        p = provider_for(autorelabel: false, relabel_on_enable: false)
        expect(p).not_to receive(:touch)
        p.ensure = :enforcing
      end

      it 'does not touch /.autorelabel again when it already exists' do
        allow(File).to receive(:exist?).with('/.autorelabel').and_return(true)
        p = provider_for(autorelabel: false)
        expect(p).not_to receive(:touch)
        p.ensure = :enforcing
      end
    end

    context 'when SELinux is permissive' do
      before(:each) do
        allow(Facter).to receive(:value).with(:selinux).and_return(true)
        allow(Facter).to receive(:value).with(:selinux_current_mode).and_return('permissive')
      end

      it 'does not request a relabel when switching to enforcing by default' do
        p = provider_for(autorelabel: false)
        expect(p).to receive(:setenforce).with('1')
        expect(p).not_to receive(:touch)
        p.ensure = :enforcing
      end

      it 'requests a relabel when switching to enforcing with autorelabel => true' do
        p = provider_for(autorelabel: true)
        expect(p).to receive(:setenforce).with('1')
        expect(p).to receive(:touch).with('/.autorelabel')
        p.ensure = :enforcing
      end
    end
  end
end
