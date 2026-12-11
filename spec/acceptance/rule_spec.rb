# frozen_string_literal: true

require 'spec_helper_acceptance'

describe 'logrotate::rule' do
  context 'with ensure => present' do
    it_behaves_like 'an idempotent resource' do
      let(:manifest) do
        <<-PUPPET
        file { '/var/log/acceptance':
          ensure => directory,
        }

        logrotate::rule { 'acceptance':
          path          => '/var/log/acceptance/weekly.log',
          rotate        => 4,
          rotate_every  => 'week',
          missingok     => true,
          ifempty       => false,
          compress      => true,
          delaycompress => true,
          sharedscripts => true,
          postrotate    => 'touch /var/log/acceptance/postrotate.ran',
        }

        logrotate::rule { 'acceptance_hourly':
          path         => '/var/log/acceptance/hourly.log',
          rotate       => 24,
          rotate_every => 'hour',
          missingok    => true,
        }
        PUPPET
      end
    end

    describe file('/etc/logrotate.d/acceptance') do
      it { is_expected.to be_file }
      it { is_expected.to be_mode 644 }
      its(:content) { is_expected.to match(%r{^/var/log/acceptance/weekly\.log \{$}) }

      %w[compress delaycompress missingok notifempty sharedscripts weekly].each do |directive|
        its(:content) { is_expected.to match(%r{^  #{directive}$}) }
      end

      its(:content) { is_expected.to match(%r{^  rotate 4$}) }
      its(:content) { is_expected.to match(%r{^  postrotate\n    touch /var/log/acceptance/postrotate\.ran\n  endscript$}) }
    end

    describe file('/etc/logrotate.d/hourly/acceptance_hourly') do
      it { is_expected.to be_file }
      its(:content) { is_expected.to match(%r{^  hourly$}) }
      its(:content) { is_expected.to match(%r{^  rotate 24$}) }
    end

    describe file('/etc/logrotate.d/acceptance_hourly') do
      it { is_expected.not_to exist }
    end

    %w[/etc/logrotate.conf /etc/logrotate.d/acceptance /etc/logrotate.d/hourly].each do |config|
      describe command("logrotate -d #{config}") do
        its(:exit_status) { is_expected.to eq 0 }
        its(:stdout) { is_expected.not_to match(%r{error}i) }
        its(:stderr) { is_expected.not_to match(%r{error}i) }
      end
    end

    # Two forced runs: delaycompress leaves .1 plain and compresses .2
    describe command(<<~SHELL) do
      set -e
      rm -f /var/log/acceptance/weekly.log* /var/log/acceptance/postrotate.ran
      for i in 1 2; do
        echo "run $i" > /var/log/acceptance/weekly.log
        logrotate -f -s /var/tmp/acceptance.state /etc/logrotate.d/acceptance
      done
      ls /var/log/acceptance
    SHELL
      its(:exit_status) { is_expected.to eq 0 }
      its(:stdout) { is_expected.to match(%r{^weekly\.log\.1$}) }
      its(:stdout) { is_expected.to match(%r{^weekly\.log\.2\.gz$}) }
      its(:stdout) { is_expected.to match(%r{^postrotate\.ran$}) }
    end
  end

  context 'with ensure => absent' do
    it_behaves_like 'an idempotent resource' do
      let(:manifest) do
        <<-PUPPET
        logrotate::rule { 'acceptance':
          ensure => absent,
        }

        logrotate::rule { 'acceptance_hourly':
          ensure       => absent,
          rotate_every => 'hour',
        }
        PUPPET
      end
    end

    %w[/etc/logrotate.d/acceptance /etc/logrotate.d/hourly/acceptance_hourly].each do |path|
      describe file(path) do
        it { is_expected.not_to exist }
      end
    end
  end

  context 'with the less common parameters' do
    it_behaves_like 'an idempotent resource' do
      let(:manifest) do
        <<-PUPPET
        file { '/var/log/acceptance-extended':
          ensure => directory,
        }

        logrotate::rule { 'acceptance_extended':
          path               => ['/var/log/acceptance-extended/one.log', '/var/log/acceptance-extended/two.log'],
          rotate             => 5,
          rotate_every       => 'month',
          compress           => true,
          compresscmd        => '/usr/bin/gzip',
          compressext        => '.gz',
          compressoptions    => '-9',
          uncompresscmd      => '/usr/bin/gunzip',
          create             => true,
          create_mode        => '0640',
          create_owner       => 'root',
          create_group       => 'root',
          createolddir       => true,
          createolddir_mode  => '0755',
          createolddir_owner => 'root',
          createolddir_group => 'root',
          dateext            => true,
          dateformat         => '-%Y%m%d',
          maxage             => 60,
          maxsize            => '1M',
          minsize            => '1k',
          missingok          => true,
          olddir             => '/var/log/acceptance-extended/old',
          sharedscripts      => true,
          su                 => true,
          su_user            => 'root',
          su_group           => 'root',
          firstaction        => 'touch /var/log/acceptance-extended/firstaction.ran',
          prerotate          => 'touch /var/log/acceptance-extended/prerotate.ran',
          postrotate         => [
            'touch /var/log/acceptance-extended/postrotate.ran',
            'touch /var/log/acceptance-extended/postrotate2.ran',
          ],
          lastaction         => 'touch /var/log/acceptance-extended/lastaction.ran',
        }
        PUPPET
      end
    end

    describe file('/etc/logrotate.d/acceptance_extended') do
      it { is_expected.to be_file }
      it { is_expected.to be_mode 644 }
      its(:content) { is_expected.to match(%r{^/var/log/acceptance-extended/one\.log /var/log/acceptance-extended/two\.log \{$}) }

      %w[
        compress
        dateext
        missingok
        monthly
        sharedscripts
      ].each do |directive|
        its(:content) { is_expected.to match(%r{^  #{directive}$}) }
      end

      {
        'compresscmd' => '/usr/bin/gzip',
        'compressext' => '.gz',
        'compressoptions' => '-9',
        'create' => '0640 root root',
        'createolddir' => '0755 root root',
        'dateformat' => '-%Y%m%d',
        'maxage' => '60',
        'maxsize' => '1M',
        'minsize' => '1k',
        'olddir' => '/var/log/acceptance-extended/old',
        'rotate' => '5',
        'su' => 'root root',
        'uncompresscmd' => '/usr/bin/gunzip',
      }.each do |directive, value|
        its(:content) { is_expected.to match(%r{^  #{directive} #{Regexp.escape(value)}$}) }
      end

      {
        'firstaction' => 'firstaction.ran',
        'lastaction' => 'lastaction.ran',
        'prerotate' => 'prerotate.ran',
      }.each do |action, marker|
        its(:content) { is_expected.to match(%r{^  #{action}\n    touch /var/log/acceptance-extended/#{marker}\n  endscript$}) }
      end

      its(:content) { is_expected.to match(%r{^  postrotate$}) }
      its(:content) { is_expected.to match(%r{^    touch /var/log/acceptance-extended/postrotate\.ran$}) }
      its(:content) { is_expected.to match(%r{^    touch /var/log/acceptance-extended/postrotate2\.ran$}) }
      its(:content) { is_expected.to match(%r{^  endscript$}) }
    end

    describe command('logrotate -d /etc/logrotate.d/acceptance_extended') do
      its(:exit_status) { is_expected.to eq 0 }
      its(:stdout) { is_expected.not_to match(%r{error}i) }
      its(:stderr) { is_expected.not_to match(%r{error}i) }
    end

    # Two non-empty logs with sharedscripts: the scripts run once, dateext and
    # delaycompress name the archives, and createolddir puts them in olddir.
    describe command(<<~SHELL) do
      set -e
      rm -rf /var/log/acceptance-extended/old /var/log/acceptance-extended/*.log* /var/log/acceptance-extended/*.ran /var/tmp/acceptance-extended.state
      for log in one two; do
        head -c 2048 /dev/zero | tr '\\0' 'x' > /var/log/acceptance-extended/$log.log
      done
      logrotate -f -s /var/tmp/acceptance-extended.state /etc/logrotate.d/acceptance_extended
      ls /var/log/acceptance-extended/old
    SHELL
      its(:exit_status) { is_expected.to eq 0 }
      its(:stdout) { is_expected.to match(%r{^one\.log-\d{8}\.gz$}) }
      its(:stdout) { is_expected.to match(%r{^two\.log-\d{8}\.gz$}) }
    end

    describe command('ls /var/log/acceptance-extended/*.ran') do
      its(:exit_status) { is_expected.to eq 0 }

      %w[firstaction prerotate postrotate postrotate2 lastaction].each do |marker|
        its(:stdout) { is_expected.to match(%r{^/var/log/acceptance-extended/#{marker}\.ran$}) }
      end
    end

    describe command('stat -c %a /var/log/acceptance-extended/one.log') do
      its(:stdout) { is_expected.to match(%r{^640$}) }
    end
  end

  context 'with a size directive' do
    it_behaves_like 'an idempotent resource' do
      let(:manifest) do
        <<-PUPPET
        logrotate::rule { 'acceptance_size':
          path      => '/var/log/acceptance-size.log',
          size      => '10M',
          rotate    => 2,
          missingok => true,
        }
        PUPPET
      end
    end

    describe file('/etc/logrotate.d/acceptance_size') do
      it { is_expected.to be_file }
      its(:content) { is_expected.to match(%r{^  size 10M$}) }
      its(:content) { is_expected.to match(%r{^  missingok$}) }
    end

    describe command('logrotate -d /etc/logrotate.d/acceptance_size') do
      its(:exit_status) { is_expected.to eq 0 }
      its(:stdout) { is_expected.not_to match(%r{error}i) }
      its(:stderr) { is_expected.not_to match(%r{error}i) }
    end
  end
end
