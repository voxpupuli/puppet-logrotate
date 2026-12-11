# frozen_string_literal: true

require 'spec_helper_acceptance'

describe 'logrotate::conf' do
  context 'with non-default parameters' do
    it_behaves_like 'an idempotent resource' do
      let(:manifest) do
        <<-PUPPET
        file { '/var/log/acceptance-conf':
          ensure => directory,
        }

        logrotate::conf { '/etc/logrotate-acceptance.conf':
          rotate          => 7,
          rotate_every    => 'day',
          compress        => true,
          delaycompress   => true,
          compresscmd     => '/usr/bin/gzip',
          compressext     => '.gz',
          compressoptions => '-9',
          create          => true,
          create_mode     => '0640',
          create_owner    => 'root',
          create_group    => 'root',
          dateext         => true,
          dateformat      => '-%Y%m%d',
          maxage          => 30,
          maxsize         => '10M',
          missingok       => true,
          ifempty         => false,
          sharedscripts   => true,
          su              => true,
          su_user         => 'root',
          su_group        => 'root',
          prerotate       => 'touch /var/log/acceptance-conf/prerotate.ran',
          postrotate      => 'touch /var/log/acceptance-conf/postrotate.ran',
        }

        logrotate::rule { 'acceptance_conf':
          path      => '/var/log/acceptance-conf/app.log',
          rotate    => 2,
          missingok => true,
        }
        PUPPET
      end
    end

    describe file('/etc/logrotate-acceptance.conf') do
      it { is_expected.to be_file }
      it { is_expected.to be_mode 644 }

      %w[
        compress
        delaycompress
        dateext
        missingok
        notifempty
        sharedscripts
      ].each do |directive|
        its(:content) { is_expected.to match(%r{^#{directive}$}) }
      end

      {
        'compresscmd' => '/usr/bin/gzip',
        'compressext' => '.gz',
        'compressoptions' => '-9',
        'create' => '0640 root root',
        'dateformat' => '-%Y%m%d',
        'maxage' => '30',
        'maxsize' => '10M',
        'rotate' => '7',
        'su' => 'root root',
      }.each do |directive, value|
        its(:content) { is_expected.to match(%r{^#{directive} #{Regexp.escape(value)}$}) }
      end

      its(:content) { is_expected.to match(%r{^daily$}) }
      its(:content) { is_expected.to match(%r{^include /etc/logrotate\.d$}) }
      its(:content) { is_expected.to match(%r{^prerotate\n  touch /var/log/acceptance-conf/prerotate\.ran\nendscript$}) }
      its(:content) { is_expected.to match(%r{^postrotate\n  touch /var/log/acceptance-conf/postrotate\.ran\nendscript$}) }
    end

    describe file('/etc/logrotate.d/acceptance_conf') do
      it { is_expected.to be_file }
      its(:content) { is_expected.to match(%r{^/var/log/acceptance-conf/app\.log \{$}) }
    end

    describe command('logrotate -d /etc/logrotate-acceptance.conf') do
      its(:exit_status) { is_expected.to eq 0 }
      its(:stdout) { is_expected.not_to match(%r{error}i) }
      its(:stderr) { is_expected.not_to match(%r{error}i) }
    end

    # Forced rotation through the custom main config: the global dateext,
    # delaycompress and script options apply to the included rule.
    describe command(<<~SHELL) do
      set -e
      rm -f /var/log/acceptance-conf/app.log* /var/log/acceptance-conf/*.ran /var/tmp/acceptance-conf.state
      echo "acceptance" > /var/log/acceptance-conf/app.log
      logrotate -f -s /var/tmp/acceptance-conf.state /etc/logrotate-acceptance.conf
      ls /var/log/acceptance-conf
    SHELL
      its(:exit_status) { is_expected.to eq 0 }
      its(:stdout) { is_expected.to match(%r{^app\.log-\d{8}$}) }
      its(:stdout) { is_expected.to match(%r{^prerotate\.ran$}) }
      its(:stdout) { is_expected.to match(%r{^postrotate\.ran$}) }
    end
  end

  context 'with ensure => absent' do
    it_behaves_like 'an idempotent resource' do
      let(:manifest) do
        "logrotate::conf { '/etc/logrotate-acceptance.conf': ensure => 'absent' }"
      end
    end

    describe file('/etc/logrotate-acceptance.conf') do
      it { is_expected.not_to exist }
    end
  end
end
