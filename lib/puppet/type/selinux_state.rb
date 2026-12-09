require 'puppet/parameter/boolean'

Puppet::Type.newtype(:selinux_state) do
  @doc = 'Toggle the enforcement of selinux'

  newparam(:name, namevar: true) do
    desc 'An arbitrary, but unique, name for the resource.'
  end

  newparam(:autorelabel, boolean: true, parent: Puppet::Parameter::Boolean) do
    desc 'Request a relabel (/.autorelabel) on every transition to a more
      restrictive state: disabled to permissive or enforcing, and permissive
      to enforcing.'

    defaultto 'true'
  end

  newparam(:relabel_on_enable, boolean: true, parent: Puppet::Parameter::Boolean) do
    desc 'Request a relabel (/.autorelabel) when SELinux is enabled from the
      disabled state, whatever autorelabel is set to. An unlabeled filesystem
      cannot boot in enforcing mode.'

    defaultto 'true'
  end

  newproperty(:ensure) do
    desc 'Set the SELinux state on the system'
    defaultto(:enforcing)
    newvalues(:false, :true, :disabled, :permissive, :enforcing)

    munge do |value|
      case value
      when true, 'true'
        value = :enforcing
      when false, 'false'
        value = :disabled
      end

      value
    end
  end

  # Autorequire ALL Selbooleans
  autorequire(:selboolean) do
    req = []
    resource = catalog.resources.grep(Puppet::Type.type(:selboolean))
    unless resource.empty?
      req << resource
    end
    req.flatten!
    req.each { |r| debug "Autorequiring #{r}" }
    req
  end
end
