# Copyright (c) 2026-present, Meta Platforms, Inc. and affiliates.
# All rights reserved.
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#     http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

require 'fileutils'
require 'logger'
require 'open3'
require 'tmpdir'
require 'between_meals/util'
require_relative '../lib/taste_tester/logging'
require_relative '../lib/taste_tester/config'
require_relative '../lib/taste_tester/host'

describe TasteTester::Host do
  let(:config_hash) { TasteTester::Config.save(true) }
  let(:tmpdir) { Dir.mktmpdir }
  let(:host) { TasteTester::Host.new('mock_host', nil) }

  before do
    TasteTester::Config.restore(config_hash)
    TasteTester::Config.chef_config_path tmpdir
    TasteTester::Config.chef_config 'client.rb'
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with('USER').and_return('alice')
  end

  after do
    TasteTester::Config.restore(config_hash)
    FileUtils.remove_entry(tmpdir) if File.exist?(tmpdir)
  end

  context 'with a POSIX target' do
    # Runs the check with PATH set to an empty directory, so it can only use
    # shell builtins (no awk). Returns [stdout, exit status].
    def run_check(client_rb)
      File.write(File.join(tmpdir, 'client.rb'), client_rb)
      empty = File.join(tmpdir, 'empty')
      Dir.mkdir(empty)
      out, status = Open3.capture2(
        { 'PATH' => empty },
        '/bin/sh',
        '-c',
        host.we_testing,
      )
      [out, status.exitstatus]
    end

    it 'passes when nobody is testing' do
      expect(run_check("log_level :info\n")).to eq(['', 0])
    end

    it 'passes when we are testing' do
      expect(run_check("# TasteTester by alice\nlog_level :info\n")).
        to eq(['', 0])
    end

    it 'prints the other user and exits 42' do
      expect(run_check("# TasteTester by bob\nlog_level :info\n")).
        to eq(["bob\n", 42])
    end

    it 'reads another user from a last line with no newline' do
      expect(run_check("log_level :info\n# TasteTester by bob")).
        to eq(["bob\n", 42])
    end

    it 'passes for us on a last line with no newline' do
      expect(run_check("log_level :info\n# TasteTester by alice")).
        to eq(['', 0])
    end

    it 'ignores whitespace after the user' do
      expect(run_check("# TasteTester by alice \t\n")).to eq(['', 0])
    end

    it 'takes the last word for an empty user, as awk did' do
      expect(run_check("# TasteTester by \n")).to eq(["by\n", 42])
    end
  end

  context 'with a Windows target' do
    it 'still uses PowerShell' do
      TasteTester::Config.windows_target true
      expect(host.we_testing).
        to start_with("Get-Content #{tmpdir}/client.rb | ForEach-Object {")
    end
  end
end
