# frozen_string_literal: true

require 'legion/extensions/agentic/self/identity/runners/entra'

RSpec.describe Legion::Extensions::Agentic::Self::Identity::Runners::Entra do
  # Thin host class that includes the runner module so we can call runner methods directly
  let(:host_class) do
    Class.new do
      include Legion::Extensions::Agentic::Self::Identity::Runners::Entra
    end
  end

  let(:client) { host_class.new }

  # A reusable worker record hash returned by the model double
  let(:worker_record) do
    {
      worker_id:       'worker-abc',
      entra_app_id:    'app-id-123',
      entra_object_id: 'obj-id-456',
      owner_msid:      'alice@example.com',
      lifecycle_state: 'active'
    }
  end

  # Helper: build a model double that responds to .first and .where(...).all
  def build_model_double(worker_hash: worker_record, active_all: [])
    worker_double = instance_double('DigitalWorker')
    allow(worker_double).to receive(:to_hash).and_return(worker_hash)
    allow(worker_double).to receive(:update)

    scope_double = double('Scope')
    allow(scope_double).to receive(:all).and_return(active_all)
    allow(scope_double).to receive(:update)

    model_double = double('DigitalWorker model')
    allow(model_double).to receive(:first).and_return(worker_double)
    allow(model_double).to receive(:where).and_return(scope_double)

    model_double
  end

  def stub_data_model(model_double)
    allow(client).to receive(:data_connected?).and_return(true)
    stub_const('Legion::Data::Model::DigitalWorker', model_double)
  end

  # ---------------------------------------------------------------------------
  # validate_worker_identity
  # ---------------------------------------------------------------------------

  describe '#validate_worker_identity' do
    context 'when the worker exists with an entra_app_id' do
      it 'returns valid: true with identity fields' do
        stub_data_model(build_model_double)

        result = client.validate_worker_identity(worker_id: 'worker-abc')

        expect(result[:valid]).to be true
        expect(result[:worker_id]).to eq('worker-abc')
        expect(result[:entra_app_id]).to eq('app-id-123')
        expect(result[:owner_msid]).to eq('alice@example.com')
        expect(result[:lifecycle]).to eq('active')
        expect(result[:validated_at]).to be_a(Time)
      end

      it 'uses the caller-supplied entra_app_id when provided' do
        stub_data_model(build_model_double)

        result = client.validate_worker_identity(worker_id: 'worker-abc', entra_app_id: 'override-app-id')

        expect(result[:valid]).to be true
        expect(result[:entra_app_id]).to eq('override-app-id')
      end
    end

    context 'when the worker does not exist' do
      it 'returns valid: false with an error message' do
        model_double = double('DigitalWorker model')
        allow(model_double).to receive(:first).and_return(nil)
        stub_data_model(model_double)

        result = client.validate_worker_identity(worker_id: 'no-such-worker')

        expect(result[:valid]).to be false
        expect(result[:error]).to eq('worker not found')
      end
    end

    context 'when Data is disconnected' do
      it 'returns valid: false because find_worker returns nil' do
        result = client.validate_worker_identity(worker_id: 'worker-abc')

        expect(result[:valid]).to be false
        expect(result[:error]).to eq('worker not found')
      end
    end

    context 'when the worker record has no entra_app_id' do
      it 'returns valid: false with no entra_app_id error' do
        worker_without_app = worker_record.merge(entra_app_id: nil)
        stub_data_model(build_model_double(worker_hash: worker_without_app))

        result = client.validate_worker_identity(worker_id: 'worker-abc')

        expect(result[:valid]).to be false
        expect(result[:error]).to eq('no entra_app_id')
      end
    end
  end

  # ---------------------------------------------------------------------------
  # validate_worker_identity — JWKS token validation
  # ---------------------------------------------------------------------------

  describe '#validate_worker_identity (JWKS)' do
    context 'without token' do
      it 'returns valid without token validation' do
        stub_data_model(build_model_double)

        result = client.validate_worker_identity(worker_id: 'worker-abc')
        expect(result[:valid]).to be true
        expect(result).not_to have_key(:claims)
      end
    end

    around do |example|
      Legion::Settings.with_overlay(identity: { entra: { tenant_id: 'tenant-1' } }) { example.run }
    end

    context 'with token and JWKS support' do
      let(:claims) { { sub: 'worker-abc', iss: 'https://login.microsoftonline.com/tenant-1/v2.0' } }

      before do
        stub_data_model(build_model_double)
        allow(Legion::Crypt::JWT).to receive(:verify_with_jwks).and_return(claims)
      end

      it 'validates the token via JWKS' do
        result = client.validate_worker_identity(worker_id: 'worker-abc', token: 'jwt-token')
        expect(result[:valid]).to be true
        expect(result[:claims]).to eq(claims)
      end

      it 'passes correct JWKS URL and issuer' do
        expect(Legion::Crypt::JWT).to receive(:verify_with_jwks).with(
          'jwt-token',
          jwks_url: 'https://login.microsoftonline.com/tenant-1/discovery/v2.0/keys',
          issuers:  ['https://login.microsoftonline.com/tenant-1/v2.0'],
          audience: 'app-id-123'
        )
        client.validate_worker_identity(worker_id: 'worker-abc', token: 'jwt-token')
      end
    end

    context 'when token is expired' do
      before do
        stub_data_model(build_model_double)
        allow(Legion::Crypt::JWT).to receive(:verify_with_jwks)
          .and_raise(Legion::Crypt::JWT::ExpiredTokenError, 'token has expired')
      end

      it 'returns valid false with token_expired error' do
        result = client.validate_worker_identity(worker_id: 'worker-abc', token: 'expired-jwt')
        expect(result[:valid]).to be false
        expect(result[:error]).to eq('token_expired')
      end
    end

    context 'when token signature is invalid' do
      before do
        stub_data_model(build_model_double)
        allow(Legion::Crypt::JWT).to receive(:verify_with_jwks)
          .and_raise(Legion::Crypt::JWT::InvalidTokenError, 'signature verification failed')
      end

      it 'returns valid false with token_invalid error' do
        result = client.validate_worker_identity(worker_id: 'worker-abc', token: 'bad-jwt')
        expect(result[:valid]).to be false
        expect(result[:error]).to eq('token_invalid')
      end
    end

    context 'when no tenant_id configured' do
      before do
        stub_data_model(build_model_double)
      end

      it 'returns valid false with no tenant_id error' do
        result = Legion::Settings.with_overlay(identity: { entra: { tenant_id: nil } }) do
          client.validate_worker_identity(worker_id: 'worker-abc', token: 'jwt-token')
        end
        expect(result[:valid]).to be false
        expect(result[:error]).to eq('no tenant_id configured')
      end
    end
  end

  # ---------------------------------------------------------------------------
  # refresh_access_token
  # ---------------------------------------------------------------------------

  describe '#refresh_access_token' do
    let(:vault_secrets_mod) do
      Module.new do
        def self.read_client_secret(**)
          { client_id: 'app-id', client_secret: 'secret-val' }
        end
      end
    end

    before do
      require 'legion/extensions/agentic/self/identity/helpers/token_cache'
      Legion::Extensions::Agentic::Self::Identity::Helpers::TokenCache.clear_all
      stub_const('Legion::Extensions::Agentic::Self::Identity::Helpers::VaultSecrets', vault_secrets_mod)
    end

    after { Legion::Extensions::Agentic::Self::Identity::Helpers::TokenCache.clear_all }

    it 'uses the identity provider tenant and the nested Self token scope' do
      response = instance_double(Faraday::Response, success?: true, body: Legion::JSON.dump({ access_token: 'synthetic', expires_in: 300 }))
      expect(Faraday).to receive(:post).with('https://login.microsoftonline.com/tenant-123/oauth2/v2.0/token',
                                             hash_including(scope: 'custom-scope')).and_return(response)
      overrides = { agentic: { self: { identity: { entra: { token_scope: 'custom-scope' } } } } }
      Legion::Settings.with_overlay(extensions: overrides, identity: { entra: { tenant_id: 'tenant-123', token_scope: 'ignored' } }) do
        expect(client.refresh_access_token(worker_id: 'w1')).to include(refreshed: true)
      end
    end

    it 'honors a zero refresh buffer and respects the provider lifetime over the configured default' do
      missing = instance_double(Faraday::Response, success?: true, body: Legion::JSON.dump({ access_token: 'synthetic' }))
      expired = instance_double(Faraday::Response, success?: true, body: Legion::JSON.dump({ access_token: 'synthetic', expires_in: 0 }))
      expect(Faraday).to receive(:post).twice.and_return(missing, expired)
      overrides = { agentic: { self: { identity: { entra: { token_ttl: 45, token_refresh_buffer: 0 } } } } }
      Legion::Settings.with_overlay(extensions: overrides, identity: { entra: { tenant_id: 'test' } }) do
        result = client.refresh_access_token(worker_id: 'w1')
        expect(result[:expires_at] - Time.now).to be_within(2).of(45)
        expect(client.refresh_access_token(worker_id: 'w1')[:source]).to eq(:cache)
        client.refresh_access_token(worker_id: 'w1', force: true)
        expect(Legion::Extensions::Agentic::Self::Identity::Helpers::TokenCache.fetch(worker_id: 'w1')).to be_nil
      end
    end

    it 'surfaces a malformed helper contract' do
      allow(vault_secrets_mod).to receive(:read_client_secret).and_raise(NoMethodError)
      expect { client.refresh_access_token(worker_id: 'w1') }.to raise_error(NoMethodError)
    end

    it 'returns cached token when available and not expiring' do
      Legion::Extensions::Agentic::Self::Identity::Helpers::TokenCache.store(worker_id: 'w1', token: 'cached', expires_in: 3600)
      result = client.refresh_access_token(worker_id: 'w1')
      expect(result[:refreshed]).to be false
      expect(result[:source]).to eq(:cache)
    end

    it 'returns error when vault unavailable' do
      vault_nil = Module.new do
        def self.read_client_secret(**) = nil
      end
      stub_const('Legion::Extensions::Agentic::Self::Identity::Helpers::VaultSecrets', vault_nil)
      result = client.refresh_access_token(worker_id: 'w1')
      expect(result[:error]).to eq('vault_unavailable')
    end

    it 'returns error when no tenant_id' do
      result = Legion::Settings.with_overlay(identity: { entra: { tenant_id: nil } }) do
        client.refresh_access_token(worker_id: 'w1')
      end
      expect(result[:error]).to eq('no_tenant_id')
    end
  end

  # ---------------------------------------------------------------------------
  # rotate_client_secret
  # ---------------------------------------------------------------------------

  describe '#rotate_client_secret' do
    it 'returns no action when no expiry tracked' do
      vault_mod = Module.new do
        def self.read_client_secret(**) = { client_secret: 'val' }
      end
      stub_const('Legion::Extensions::Agentic::Self::Identity::Helpers::VaultSecrets', vault_mod)

      result = client.rotate_client_secret(worker_id: 'w1')
      expect(result[:action_required]).to be false
      expect(result[:reason]).to eq('no_expiry_tracked')
    end

    it 'emits warning when rotation not enabled and secret expiring' do
      vault_mod = Module.new do
        def self.read_client_secret(**)
          { client_secret: 'val', client_secret_expires_at: (Time.now + (86_400 * 10)).iso8601 }
        end
      end
      stub_const('Legion::Extensions::Agentic::Self::Identity::Helpers::VaultSecrets', vault_mod)

      result = client.rotate_client_secret(worker_id: 'w1')
      expect(result[:action_required]).to be true
      expect(result[:days_remaining]).to be_within(0.5).of(10.0)
    end

    it 'returns no action when secret has plenty of time' do
      vault_mod = Module.new do
        def self.read_client_secret(**)
          { client_secret: 'val', client_secret_expires_at: (Time.now + (86_400 * 60)).iso8601 }
        end
      end
      stub_const('Legion::Extensions::Agentic::Self::Identity::Helpers::VaultSecrets', vault_mod)

      result = client.rotate_client_secret(worker_id: 'w1')
      expect(result[:action_required]).to be false
      expect(result[:days_remaining]).to be > 30
    end

    it 'respects explicit false and a zero-day buffer in the Self namespace' do
      allow(Legion::Extensions::Agentic::Self::Identity::Helpers::VaultSecrets).to receive(:read_client_secret)
        .and_return({ client_secret_expires_at: (Time.now + 86_400).iso8601 })
      overrides = { agentic: { self: { identity: { entra: { rotation_enabled: false, rotation_buffer_days: 0 } } } } }
      Legion::Settings.with_overlay(extensions: overrides, identity: { entra: { rotation_enabled: true } }) do
        expect(client.rotate_client_secret(worker_id: 'w1')).to include(rotated: false, action_required: false)
      end
    end

    context 'when rotation_enabled is true and secret is expiring' do
      around do |example|
        overrides = { agentic: { self: { identity: { entra: { rotation_enabled: true } } } } }
        Legion::Settings.with_overlay(extensions: overrides) { example.run }
      end

      it 'emits a warning log when graph api rotation is not implemented' do
        vault_mod = Module.new do
          def self.read_client_secret(**)
            { client_secret: 'val', client_secret_expires_at: (Time.now + (86_400 * 10)).iso8601 }
          end
        end
        stub_const('Legion::Extensions::Agentic::Self::Identity::Helpers::VaultSecrets', vault_mod)

        warned = false
        logger = double('log')
        allow(client).to receive(:log).and_return(logger)
        allow(logger).to receive(:warn) do |msg|
          warned = true if msg.include?('graph_api_rotation_not_implemented') ||
                           msg.include?('Graph API rotation is not yet implemented')
        end

        result = client.rotate_client_secret(worker_id: 'w1')

        expect(warned).to be true
        expect(result[:rotated]).to be false
        expect(result[:error]).to eq('graph_api_rotation_not_implemented')
        expect(result[:action_required]).to include('Manual rotation needed')
      end

      it 'returns dry_run result without warning when dry_run: true' do
        vault_mod = Module.new do
          def self.read_client_secret(**)
            { client_secret: 'val', client_secret_expires_at: (Time.now + (86_400 * 10)).iso8601 }
          end
        end
        stub_const('Legion::Extensions::Agentic::Self::Identity::Helpers::VaultSecrets', vault_mod)

        expect(client.log).not_to receive(:warn).with(a_string_including('not yet implemented'))

        result = client.rotate_client_secret(worker_id: 'w1', dry_run: true)
        expect(result[:dry_run]).to be true
        expect(result[:would_rotate]).to be true
      end
    end
  end

  # ---------------------------------------------------------------------------
  # sync_owner
  # ---------------------------------------------------------------------------

  describe '#sync_owner' do
    context 'when the worker does not exist' do
      it 'returns synced: false with error' do
        model_double = double('DigitalWorker model')
        allow(model_double).to receive(:first).and_return(nil)
        stub_data_model(model_double)

        result = client.sync_owner(worker_id: 'no-such-worker')

        expect(result[:synced]).to be false
        expect(result[:error]).to eq('worker not found')
      end
    end

    context 'when credentials are unavailable' do
      it 'falls back to local source' do
        stub_data_model(build_model_double)
        allow(client).to receive(:resolve_graph_credentials).and_return(nil)

        result = client.sync_owner(worker_id: 'worker-abc')

        expect(result[:synced]).to be true
        expect(result[:source]).to eq(:local)
        expect(result[:owner_msid]).to eq('alice@example.com')
      end
    end

    context 'when Graph API call succeeds' do
      before do
        stub_data_model(build_model_double)
        allow(client).to receive(:resolve_graph_credentials)
          .and_return({ tenant_id: 't', client_id: 'c', client_secret: 's' })

        graph_token = Legion::Extensions::Agentic::Self::Identity::Helpers::GraphToken
        allow(graph_token).to receive(:fetch).and_return('token')

        @conn = instance_double(Faraday::Connection)
        allow(Legion::Extensions::Agentic::Self::Identity::Helpers::GraphClient).to receive(:connection).and_return(@conn)
      end

      it 'returns source: :graph_api on success' do
        allow(@conn).to receive(:get)
          .and_return(double(success?: true, body: { 'value' => [{ 'id' => 'owner-123' }] }))

        result = client.sync_owner(worker_id: 'worker-abc')
        expect(result[:source]).to eq(:graph_api)
        expect(result[:synced]).to be true
      end

      it 'reports an unchanged owner accurately' do
        allow(@conn).to receive(:get)
          .and_return(double(success?: true, body: { 'value' => [{ 'id' => worker_record[:owner_msid] }] }))
        expect(client.sync_owner(worker_id: 'worker-abc')).to include(synced: true, changed: false)
      end

      it 'returns source: :local when Graph API call fails' do
        allow(@conn).to receive(:get).and_return(double(success?: false, status: 403))

        result = client.sync_owner(worker_id: 'worker-abc')
        expect(result[:synced]).to be false
        expect(result[:source]).to eq(:local)
      end
    end

    context 'when worker has no entra_object_id' do
      it 'returns error with source: :local' do
        worker_no_obj = worker_record.merge(entra_object_id: nil)
        stub_data_model(build_model_double(worker_hash: worker_no_obj))

        result = client.sync_owner(worker_id: 'worker-abc')
        expect(result[:synced]).to be false
        expect(result[:error]).to eq('no entra_object_id')
      end
    end
  end

  # ---------------------------------------------------------------------------
  # transfer_ownership
  # ---------------------------------------------------------------------------

  describe '#transfer_ownership' do
    context 'when the worker exists and the new owner differs' do
      it 'returns transferred: true with full audit fields' do
        model_double = build_model_double
        stub_data_model(model_double)

        result = client.transfer_ownership(
          worker_id:      'worker-abc',
          new_owner_msid: 'bob@example.com',
          transferred_by: 'admin@example.com',
          reason:         'role change'
        )

        expect(result[:transferred]).to be true
        expect(result[:event]).to eq(:ownership_transferred)
        expect(result[:from_owner]).to eq('alice@example.com')
        expect(result[:to_owner]).to eq('bob@example.com')
        expect(result[:transferred_by]).to eq('admin@example.com')
        expect(result[:reason]).to eq('role change')
        expect(result[:at]).to be_a(Time)
      end

      it 'emits a Legion::Events event when Legion::Events is available' do
        model_double = build_model_double
        stub_data_model(model_double)
        events_double = double('Legion::Events')
        stub_const('Legion::Events', events_double)
        expect(events_double).to receive(:emit).with('worker.ownership_transferred', hash_including(event: :ownership_transferred))

        client.transfer_ownership(
          worker_id:      'worker-abc',
          new_owner_msid: 'bob@example.com',
          transferred_by: 'admin@example.com'
        )
      end

      it 'updates the database record when Legion::Data is available' do
        worker_double = instance_double('DigitalWorker')
        allow(worker_double).to receive(:to_hash).and_return(worker_record)
        expect(worker_double).to receive(:update).with(hash_including(owner_msid: 'bob@example.com'))

        model_double = double('DigitalWorker model')
        allow(model_double).to receive(:first).and_return(worker_double)
        stub_data_model(model_double)

        client.transfer_ownership(
          worker_id:      'worker-abc',
          new_owner_msid: 'bob@example.com',
          transferred_by: 'admin@example.com'
        )
      end
    end

    context 'when new_owner_msid is the same as the current owner' do
      it 'returns transferred: false with same owner error' do
        stub_data_model(build_model_double)

        result = client.transfer_ownership(
          worker_id:      'worker-abc',
          new_owner_msid: 'alice@example.com',
          transferred_by: 'admin@example.com'
        )

        expect(result[:transferred]).to be false
        expect(result[:error]).to eq('same owner')
      end
    end

    context 'when the worker does not exist' do
      it 'returns transferred: false with worker not found error' do
        model_double = double('DigitalWorker model')
        allow(model_double).to receive(:first).and_return(nil)
        stub_data_model(model_double)

        result = client.transfer_ownership(
          worker_id:      'no-such-worker',
          new_owner_msid: 'bob@example.com',
          transferred_by: 'admin@example.com'
        )

        expect(result[:transferred]).to be false
        expect(result[:error]).to eq('worker not found')
      end
    end
  end

  # ---------------------------------------------------------------------------
  # check_orphans
  # ---------------------------------------------------------------------------

  describe '#check_orphans' do
    context 'when Data is disconnected' do
      it 'returns empty orphans with source: :unavailable' do
        result = client.check_orphans

        expect(result[:orphans]).to eq([])
        expect(result[:checked]).to eq(0)
        expect(result[:source]).to eq(:unavailable)
      end
    end

    context 'when there are no active workers' do
      it 'returns empty orphans list with checked count of 0' do
        stub_data_model(build_model_double(active_all: []))
        allow(client).to receive(:resolve_graph_credentials).and_return(nil)

        result = client.check_orphans

        expect(result[:orphans]).to eq([])
        expect(result[:checked]).to eq(0)
        expect(result[:source]).to eq(:local)
        expect(result[:checked_at]).to be_a(Time)
      end
    end

    context 'when credentials are unavailable' do
      it 'returns source: :local with workers scanned' do
        active_worker = double('DigitalWorker', worker_id: 'worker-abc', owner_msid: 'alice@example.com',
                                                entra_app_id: 'entra-app-abc')
        stub_data_model(build_model_double(active_all: [active_worker]))
        allow(client).to receive(:resolve_graph_credentials).and_return(nil)

        result = client.check_orphans

        expect(result[:checked]).to eq(1)
        expect(result[:orphans]).to eq([])
        expect(result[:source]).to eq(:local)
      end
    end

    context 'with a simulated directory lookup' do
      let(:active_worker) do
        double('DigitalWorker', worker_id: 'worker-abc', owner_msid: 'fixture-owner',
                                entra_app_id: 'entra-app-abc', entra_object_id: 'obj-456')
      end
      let(:conn) { instance_double(Faraday::Connection) }
      let(:application) { double('application', status: 200, success?: true) }

      before do
        stub_data_model(build_model_double(active_all: [active_worker]))
        allow(client).to receive(:resolve_graph_credentials).and_return({})
        allow(Legion::Extensions::Agentic::Self::Identity::Helpers::GraphToken).to receive(:fetch).and_return(nil)
        allow(Legion::Extensions::Agentic::Self::Identity::Helpers::GraphClient).to receive(:connection).and_return(conn)
        stub_const('Legion::Events', Module.new)
        allow(Legion::Events).to receive(:emit)
      end

      it 'auto-pauses a worker after the application lookup returns 404' do
        expect(conn).to receive(:get).once.with('applications/obj-456').and_return(double(status: 404, success?: false))
        expect(active_worker).to receive(:update).once.with(lifecycle_state: 'paused', updated_at: a_kind_of(Time))
        expect(client.check_orphans).to include(source: :graph_api, orphans: [include(worker_id: 'worker-abc')])
        expect(Legion::Events).to have_received(:emit).with('worker.orphan_detected', hash_including(reason: :entra_app_deleted))
      end

      it 'recognizes a missing or explicitly disabled owner' do
        allow(conn).to receive(:get).with('applications/obj-456').and_return(application)
        allow(conn).to receive(:get).with('users/fixture-owner').and_return(
          double(status: 404, success?: false), double(status: 200, success?: true, body: { 'accountEnabled' => false })
        )
        expect(active_worker).to receive(:update).twice.with(lifecycle_state: 'paused', updated_at: a_kind_of(Time))
        2.times { expect(client.check_orphans[:orphans].size).to eq(1) }
        %i[owner_deleted owner_disabled].each do |reason|
          expect(Legion::Events).to have_received(:emit).with('worker.orphan_detected', hash_including(reason: reason)).once
        end
      end

      it 'reports inconclusive denied or failed lookups without pausing or announcing deletion' do
        warnings = []
        allow(client.log).to receive(:warn) { |&block| warnings << block.call }
        expect(active_worker).not_to receive(:update)
        [400, 401, 403, 408, 429, 500, 502, 503, 504, nil].each do |status|
          failure = double(status: status, success?: false, body: { 'accountEnabled' => false })
          expect(conn).to receive(:get).with('applications/obj-456').ordered.and_return(failure)
          expect(client.check_orphans[:orphans]).to be_empty
          expect(conn).to receive(:get).with('applications/obj-456').ordered.and_return(application)
          expect(conn).to receive(:get).with('users/fixture-owner').ordered.and_return(failure)
          expect(client.check_orphans[:orphans]).to be_empty
        end
        expect(Legion::Events).not_to have_received(:emit)
        expect(warnings).to include(a_string_including('stage=application', 'status=403', 'result=inconclusive'),
                                    a_string_including('stage=owner', 'status=429', 'result=inconclusive'))
      end

      it 'does not infer disabled status from missing or malformed directory data' do
        expect(active_worker).not_to receive(:update)
        allow(conn).to receive(:get).with('applications/obj-456').and_return(application)
        [nil, [], {}, { 'accountEnabled' => 'false' }].each do |body|
          allow(conn).to receive(:get).with('users/fixture-owner').and_return(double(status: 200, success?: true, body: body))
          expect(client.check_orphans[:orphans]).to be_empty
        end
        expect(Legion::Events).not_to have_received(:emit)
      end
    end

    context 'when one worker errors during scan' do
      it 'continues scanning remaining workers' do
        w1 = double('DigitalWorker', worker_id: 'w1', owner_msid: 'a@x.com',
                                     entra_app_id: 'app1', entra_object_id: 'obj1')
        w2 = double('DigitalWorker', worker_id: 'w2', owner_msid: 'b@x.com',
                                     entra_app_id: 'app2', entra_object_id: 'obj2')
        stub_data_model(build_model_double(active_all: [w1, w2]))

        allow(client).to receive(:resolve_graph_credentials)
          .and_return({ tenant_id: 't', client_id: 'c', client_secret: 's' })
        allow(Legion::Extensions::Agentic::Self::Identity::Helpers::GraphToken).to receive(:fetch).and_return('token')

        conn = instance_double(Faraday::Connection)
        allow(Legion::Extensions::Agentic::Self::Identity::Helpers::GraphClient).to receive(:connection).and_return(conn)
        allow(conn).to receive(:get).with('applications/obj1').and_raise(Faraday::ConnectionFailed, 'timeout')
        allow(conn).to receive(:get).with('applications/obj2').and_return(double(status: 200, success?: true))
        allow(conn).to receive(:get).with('users/b@x.com').and_return(double(status: 200, success?: true, body: { 'accountEnabled' => true }))

        result = client.check_orphans
        expect(result[:checked]).to eq(2)
      end
    end
  end

  # ---------------------------------------------------------------------------
  # resolve_governance_roles
  # ---------------------------------------------------------------------------

  describe '#resolve_governance_roles' do
    let(:group_map) do
      {
        '00000000-0000-0000-0000-000000000001' => 'admin',
        '00000000-0000-0000-0000-000000000002' => 'governance-council',
        '00000000-0000-0000-0000-000000000003' => 'owner'
      }
    end

    around do |example|
      policy = { group_map: group_map.transform_keys(&:to_sym), default_role: 'governance-observer' }
      Legion::Settings.with_overlay(rbac: { entra: policy }) { example.run }
    end

    it 'respects the role configured by the host RBAC provider' do
      Legion::Settings.with_overlay(rbac: { entra: { default_role: 'reader' } }) do
        expect(client.resolve_governance_roles(groups: [])[:roles]).to eq(['reader'])
      end
    end

    it 'preserves the standalone role without an RBAC provider' do
      Legion::Settings.with_overlay(rbac: { entra: nil }) do
        expect(client.resolve_governance_roles(groups: [])[:roles]).to eq(['governance-observer'])
      end
    end

    it 'returns matched role for known group OID' do
      result = client.resolve_governance_roles(groups: ['00000000-0000-0000-0000-000000000001'])
      expect(result[:success]).to be true
      expect(result[:roles]).to eq(['admin'])
    end

    it 'returns all matched roles for multiple groups' do
      result = client.resolve_governance_roles(
        groups: %w[00000000-0000-0000-0000-000000000001 00000000-0000-0000-0000-000000000002]
      )
      expect(result[:roles]).to contain_exactly('admin', 'governance-council')
    end

    it 'returns default_role when no groups match' do
      result = client.resolve_governance_roles(groups: ['unknown-oid'])
      expect(result[:roles]).to eq(['governance-observer'])
    end

    it 'returns default_role when groups is nil' do
      result = client.resolve_governance_roles(groups: nil)
      expect(result[:roles]).to eq(['governance-observer'])
    end

    it 'returns default_role when groups is empty' do
      result = client.resolve_governance_roles(groups: [])
      expect(result[:roles]).to eq(['governance-observer'])
    end
  end
end
