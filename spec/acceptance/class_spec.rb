# frozen_string_literal: true

require 'spec_helper_acceptance'

describe 'logrotate class' do
  # Module data defaults Ubuntu and EL9+ to systemd timers, everything else to cron
  systemd_timer = fact('os.name') == 'Ubuntu' || (fact('os.family') == 'RedHat' && fact('os.release.major').to_i >= 9)

  context 'default parameters' do
    it_behaves_like 'an idempotent resource' do
      let(:manifest) { "class { 'logrotate': }" }
    end

    if systemd_timer
      %w[logrotate.timer logrotate-hourly.timer].each do |timer|
        describe service(timer) do
          it { is_expected.to be_enabled }
          it { is_expected.to be_running }
        end
      end

      %w[logrotate.service logrotate-hourly.service].each do |unit|
        describe command("systemctl start #{unit}") do
          its(:exit_status) { is_expected.to eq 0 }
        end
      end

      %w[daily hourly].each do |period|
        describe file("/etc/cron.#{period}/logrotate") do
          it { is_expected.not_to exist }
        end
      end
    else
      %w[daily hourly].each do |period|
        describe file("/etc/cron.#{period}/logrotate") do
          it { is_expected.to be_file }
          it { is_expected.to be_mode 700 }
        end

        describe command("/etc/cron.#{period}/logrotate") do
          its(:exit_status) { is_expected.to eq 0 }
        end
      end
    end
  end

  if systemd_timer
    context 'with cron instead of systemd timers' do
      it_behaves_like 'an idempotent resource' do
        let(:manifest) do
          <<-PUPPET
          # Provides /etc/cron.hourly, which minimal images lack
          package { $facts['os']['family'] ? { 'RedHat' => 'cronie', default => 'cron' }:
            ensure => installed,
            before => Class['logrotate'],
          }

          class { 'logrotate':
            ensure_cron_daily           => 'present',
            ensure_cron_hourly          => 'present',
            ensure_systemd_timer        => 'absent',
            ensure_systemd_timer_hourly => 'absent',
          }
          PUPPET
        end
      end

      describe service('logrotate.timer') do
        it { is_expected.not_to be_enabled }
        it { is_expected.not_to be_running }
      end

      %w[
        /etc/systemd/system/logrotate-hourly.timer
        /etc/systemd/system/logrotate-hourly.service
        /etc/systemd/system/logrotate.service.d/logrotate-flock.conf
      ].each do |path|
        describe file(path) do
          it { is_expected.not_to exist }
        end
      end

      %w[daily hourly].each do |period|
        describe file("/etc/cron.#{period}/logrotate") do
          it { is_expected.to be_file }
          it { is_expected.to be_mode 700 }
        end

        describe command("/etc/cron.#{period}/logrotate") do
          its(:exit_status) { is_expected.to eq 0 }
        end
      end
    end
  end

  context 'with the config hash' do
    it_behaves_like 'an idempotent resource' do
      let(:manifest) do
        <<-PUPPET
        class { 'logrotate':
          config => {
            rotate        => 3,
            rotate_every  => 'day',
            compress      => true,
            delaycompress => true,
            create        => true,
            create_mode   => '0644',
            create_owner  => 'root',
            create_group  => 'root',
            dateext       => true,
            dateformat    => '-%Y%m%d',
            maxage        => 14,
            missingok     => true,
            ifempty       => false,
            sharedscripts => true,
            postrotate    => 'touch /var/log/acceptance-config.postrotate',
          },
        }
        PUPPET
      end
    end

    describe file('/etc/logrotate.conf') do
      it { is_expected.to be_file }
      it { is_expected.to be_mode 644 }
      its(:content) { is_expected.to match(%r{^rotate 3$}) }
      its(:content) { is_expected.to match(%r{^daily$}) }
      its(:content) { is_expected.to match(%r{^compress$}) }
      its(:content) { is_expected.to match(%r{^delaycompress$}) }
      its(:content) { is_expected.to match(%r{^create 0644 root root$}) }
      its(:content) { is_expected.to match(%r{^dateext$}) }
      its(:content) { is_expected.to match(%r{^dateformat -%Y%m%d$}) }
      its(:content) { is_expected.to match(%r{^maxage 14$}) }
      its(:content) { is_expected.to match(%r{^missingok$}) }
      its(:content) { is_expected.to match(%r{^notifempty$}) }
      its(:content) { is_expected.to match(%r{^sharedscripts$}) }
      its(:content) { is_expected.to match(%r{^include /etc/logrotate\.d$}) }
      its(:content) { is_expected.to match(%r{^postrotate\n  touch /var/log/acceptance-config\.postrotate\nendscript$}) }
    end

    describe command('logrotate -d /etc/logrotate.conf') do
      its(:exit_status) { is_expected.to eq 0 }
      its(:stdout) { is_expected.not_to match(%r{error}i) }
      its(:stderr) { is_expected.not_to match(%r{error}i) }
    end
  end

  context 'with the rules hash' do
    it_behaves_like 'an idempotent resource' do
      let(:manifest) do
        <<-PUPPET
        file { '/var/log/acceptance-rules':
          ensure => directory,
        }

        class { 'logrotate':
          rules => {
            'acceptance_rules' => {
              path      => '/var/log/acceptance-rules/app.log',
              rotate    => 3,
              compress  => true,
              missingok => true,
            },
          },
        }
        PUPPET
      end
    end

    describe file('/etc/logrotate.d/acceptance_rules') do
      it { is_expected.to be_file }
      it { is_expected.to be_mode 644 }
      its(:content) { is_expected.to match(%r{^/var/log/acceptance-rules/app\.log \{$}) }
      its(:content) { is_expected.to match(%r{^  rotate 3$}) }
      its(:content) { is_expected.to match(%r{^  compress$}) }
      its(:content) { is_expected.to match(%r{^  missingok$}) }
    end

    describe command('logrotate -d /etc/logrotate.d/acceptance_rules') do
      its(:exit_status) { is_expected.to eq 0 }
      its(:stdout) { is_expected.not_to match(%r{error}i) }
      its(:stderr) { is_expected.not_to match(%r{error}i) }
    end
  end
end
