#if DEBUG
  import Foundation

  /// Policy experiment using fabricated identities and fabricated proofs.
  ///
  /// It is not authentication, a registry, a network service, or persistent storage.
  actor SyntheticIdentityLinkProbe {
    enum Provider: Hashable, Sendable { case apple, google }

    struct Identity: Hashable, Sendable {
      let provider: Provider
      let subject: UUID
    }

    struct Proof: Sendable {
      fileprivate let token: UUID
      fileprivate let identity: Identity
      fileprivate let identityEpoch: UUID
    }

    private struct Account {
      let origin: Identity
      var identities: Set<Identity>
      var epoch: UUID
    }

    private struct Proposal {
      let account: UUID
      let identity: Identity
      let epoch: UUID
      let identityEpoch: UUID
    }

    private var proofs: [UUID: Proof] = [:]
    private var identityEpochs: [Identity: UUID] = [:]
    private var accounts: [UUID: Account] = [:]
    private var owners: [Identity: UUID] = [:]
    private var proposals: [UUID: Proposal] = [:]

    /// Anyone can mint a fixture proof.
    ///
    /// Never use this as real verification.
    func fakeProof(for identity: Identity) -> Proof {
      let token = UUID()
      let identityEpoch = identityEpochs[identity] ?? UUID()
      identityEpochs[identity] = identityEpoch
      let proof = Proof(token: token, identity: identity, identityEpoch: identityEpoch)
      proofs[token] = proof
      return proof
    }

    func create(origin proof: Proof) -> UUID? {
      guard let origin = consume(proof), owners[origin] == nil else { return nil }
      let id = UUID()
      accounts[id] = Account(origin: origin, identities: [origin], epoch: UUID())
      owners[origin] = id
      identityEpochs[origin] = UUID()
      return id
    }

    /// The candidate stays pending until the original identity confirms it.
    func propose(account id: UUID, current: Proof, candidate: Proof) -> UUID? {
      guard let current = consume(current), let candidate = consume(candidate),
        let account = accounts[id], account.identities.contains(current),
        owners[candidate] == nil,
        !account.identities.contains(where: { $0.provider == candidate.provider })
      else { return nil }
      let proposalID = UUID()
      guard let identityEpoch = identityEpochs[candidate] else { return nil }
      proposals[proposalID] = Proposal(
        account: id, identity: candidate, epoch: account.epoch, identityEpoch: identityEpoch)
      return proposalID
    }

    func confirm(_ id: UUID, origin proof: Proof, approved: Bool) -> Bool {
      guard let proposal = proposals[id], let identity = consume(proof),
        var account = accounts[proposal.account], account.origin == identity
      else { return false }
      proposals.removeValue(forKey: id)
      guard approved, account.epoch == proposal.epoch, owners[proposal.identity] == nil,
        identityEpochs[proposal.identity] == proposal.identityEpoch,
        !account.identities.contains(where: { $0.provider == proposal.identity.provider })
      else { return false }
      account.identities.insert(proposal.identity)
      account.epoch = UUID()
      accounts[proposal.account] = account
      owners[proposal.identity] = proposal.account
      identityEpochs[proposal.identity] = UUID()
      return true
    }

    /// This models removal of an additional identity only, not account deletion or recovery when
    /// the original identity is unavailable.
    func unlink(account id: UUID, identity: Identity, origin proof: Proof) -> Bool {
      guard let confirmed = consume(proof), var account = accounts[id],
        account.origin == confirmed, identity != account.origin,
        account.identities.contains(identity), owners[identity] == id
      else { return false }
      account.identities.remove(identity)
      account.epoch = UUID()
      accounts[id] = account
      owners.removeValue(forKey: identity)
      identityEpochs[identity] = UUID()
      return true
    }

    func owner(of identity: Identity) -> UUID? { owners[identity] }

    private func consume(_ proof: Proof) -> Identity? {
      guard let stored = proofs.removeValue(forKey: proof.token),
        stored.identity == proof.identity, stored.identityEpoch == proof.identityEpoch,
        identityEpochs[proof.identity] == proof.identityEpoch
      else { return nil }
      return proof.identity
    }
  }
#endif
