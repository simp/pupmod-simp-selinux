Puppet::Type.type(:selinux_state).provide(:selinux_state) do
  desc 'Set the SELinux state on the machine, and optionally relabel the filesystem.'

  commands setenforce: '/usr/sbin/setenforce'
  commands touch: '/bin/touch'

  def relabel?(should)
    on_cases  = ['enforcing', :true]
    off_cases = ['permissive', 'disabled', :false]

    return true if (should == 'permissive') && (self.ensure == 'disabled')
    on_cases.include?(should) && off_cases.include?(self.ensure)
  end

  # Leaving the disabled state always needs a relabel
  def enabling?(should)
    self.ensure == 'disabled' && ['enforcing', 'permissive', 'true'].include?(should)
  end

  def ensure
    return 'disabled' if String(Facter.value(:selinux)) == 'false'
    Facter.value(:selinux_current_mode).downcase
  end

  def ensure=(should)
    # You can't enforce/disable selinux if it's currently disabled
    # so don't try.
    if String(Facter.value(:selinux)) != 'false'
      case String(should)
      when 'enforcing'
        setenforce '1'
      else
        setenforce '0'
      end
    end

    should = String(should)
    return unless (resource[:relabel_on_enable] && enabling?(should)) || (resource[:autorelabel] && relabel?(should))

    # Already requested, e.g. on an earlier run while SELinux stays disabled
    return if File.exist?('/.autorelabel')

    touch '/.autorelabel'
  end
end
