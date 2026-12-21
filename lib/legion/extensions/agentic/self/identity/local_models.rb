# frozen_string_literal: true

require 'legion/data/local'
require 'legion/data/helper'
require 'legion/logging/helper'

# Self owns these two tables and their local migration. The initial binding is
# made after migration. Operations use the handle in the current transaction.
module Legion
  module Data
    module Model
      module Local
        module Identity
          extend Legion::Data::Helper

          class Fingerprint < Sequel::Model(local_data_connection).Model(:identity_fingerprint)
            include Legion::Logging::Helper
            extend Legion::Data::Model::Local
          end

          class Meta < Sequel::Model(local_data_connection).Model(:identity_meta)
            include Legion::Logging::Helper
            extend Legion::Data::Model::Local
          end
        end
      end
    end
  end
end
