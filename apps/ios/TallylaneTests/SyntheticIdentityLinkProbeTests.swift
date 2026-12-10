#if DEBUG
  import Foundation
  import XCTest
  @testable import TallylanePrototype

  @MainActor
  final class SyntheticIdentityLinkProbeTests: XCTestCase {
    func testCandidateStaysPendingUntilOriginalIdentityConfirms() async throws {
      let probe = SyntheticIdentityLinkProbe()
      let apple = SyntheticIdentityLinkProbe.Identity(provider: .apple, subject: UUID())
      let google = SyntheticIdentityLinkProbe.Identity(provider: .google, subject: UUID())
      let createProof = await probe.fakeProof(for: apple)
      let accountValue = await probe.create(origin: createProof)
      let account = try XCTUnwrap(accountValue)
      let current = await probe.fakeProof(for: apple)
      let candidate = await probe.fakeProof(for: google)
      let requestValue = await probe.propose(
        account: account, current: current, candidate: candidate)
      let request = try XCTUnwrap(requestValue)
      let pendingOwner = await probe.owner(of: google)
      XCTAssertNil(pendingOwner)

      let wrong = await probe.fakeProof(for: google)
      let acceptedWrong = await probe.confirm(request, origin: wrong, approved: true)
      XCTAssertFalse(acceptedWrong)
      let origin = await probe.fakeProof(for: apple)
      let accepted = await probe.confirm(request, origin: origin, approved: true)
      let owner = await probe.owner(of: google)
      XCTAssertTrue(accepted)
      XCTAssertEqual(owner, account)
      let replay = await probe.confirm(request, origin: origin, approved: true)
      XCTAssertFalse(replay)
    }

    func testDeclineAndInvalidProofDoNotLinkOrMergeAccounts() async throws {
      let probe = SyntheticIdentityLinkProbe()
      let first = SyntheticIdentityLinkProbe.Identity(provider: .apple, subject: UUID())
      let other = SyntheticIdentityLinkProbe.Identity(provider: .apple, subject: UUID())
      let google = SyntheticIdentityLinkProbe.Identity(provider: .google, subject: UUID())
      let firstProof = await probe.fakeProof(for: first)
      let otherProof = await probe.fakeProof(for: other)
      let accountValue = await probe.create(origin: firstProof)
      let otherValue = await probe.create(origin: otherProof)
      let account = try XCTUnwrap(accountValue)
      let otherAccount = try XCTUnwrap(otherValue)
      let replay = await probe.create(origin: firstProof)
      XCTAssertNil(replay)

      let wrongCurrent = await probe.fakeProof(for: other)
      let candidate = await probe.fakeProof(for: google)
      let wrongRequest = await probe.propose(
        account: account, current: wrongCurrent, candidate: candidate)
      XCTAssertNil(wrongRequest)
      let current = await probe.fakeProof(for: first)
      let nextCandidate = await probe.fakeProof(for: google)
      let requestValue = await probe.propose(
        account: account, current: current, candidate: nextCandidate)
      let request = try XCTUnwrap(requestValue)
      let denial = await probe.fakeProof(for: first)
      let accepted = await probe.confirm(request, origin: denial, approved: false)
      let googleOwner = await probe.owner(of: google)
      let otherOwner = await probe.owner(of: other)
      XCTAssertFalse(accepted)
      XCTAssertNil(googleOwner)
      XCTAssertEqual(otherOwner, otherAccount)
    }

    func testOriginalIdentityMustAuthorizeUnlinkingAnotherIdentity() async throws {
      let probe = SyntheticIdentityLinkProbe()
      let apple = SyntheticIdentityLinkProbe.Identity(provider: .apple, subject: UUID())
      let google = SyntheticIdentityLinkProbe.Identity(provider: .google, subject: UUID())
      let create = await probe.fakeProof(for: apple)
      let accountValue = await probe.create(origin: create)
      let account = try XCTUnwrap(accountValue)
      let current = await probe.fakeProof(for: apple)
      let candidate = await probe.fakeProof(for: google)
      let requestValue = await probe.propose(
        account: account, current: current, candidate: candidate)
      let request = try XCTUnwrap(requestValue)
      let approval = await probe.fakeProof(for: apple)
      let linked = await probe.confirm(request, origin: approval, approved: true)
      XCTAssertTrue(linked)

      let wrong = await probe.fakeProof(for: google)
      let wrongUnlink = await probe.unlink(account: account, identity: google, origin: wrong)
      XCTAssertFalse(wrongUnlink)
      let original = await probe.fakeProof(for: apple)
      let removed = await probe.unlink(account: account, identity: google, origin: original)
      XCTAssertTrue(removed)
      let googleOwner = await probe.owner(of: google)
      let appleOwner = await probe.owner(of: apple)
      XCTAssertNil(googleOwner)
      XCTAssertEqual(appleOwner, account)
      let originProof = await probe.fakeProof(for: apple)
      let removeOrigin = await probe.unlink(account: account, identity: apple, origin: originProof)
      XCTAssertFalse(removeOrigin)
    }

    func testConcurrentClaimsCannotBindIdentityToTwoAccounts() async throws {
      let probe = SyntheticIdentityLinkProbe()
      let first = SyntheticIdentityLinkProbe.Identity(provider: .apple, subject: UUID())
      let second = SyntheticIdentityLinkProbe.Identity(provider: .apple, subject: UUID())
      let candidate = SyntheticIdentityLinkProbe.Identity(provider: .google, subject: UUID())
      let firstCreate = await probe.fakeProof(for: first)
      let secondCreate = await probe.fakeProof(for: second)
      let firstValue = await probe.create(origin: firstCreate)
      let secondValue = await probe.create(origin: secondCreate)
      let firstAccount = try XCTUnwrap(firstValue)
      let secondAccount = try XCTUnwrap(secondValue)
      let firstCurrent = await probe.fakeProof(for: first)
      let firstCandidate = await probe.fakeProof(for: candidate)
      let secondCurrent = await probe.fakeProof(for: second)
      let secondCandidate = await probe.fakeProof(for: candidate)
      let firstRequestValue = await probe.propose(
        account: firstAccount, current: firstCurrent, candidate: firstCandidate)
      let secondRequestValue = await probe.propose(
        account: secondAccount, current: secondCurrent, candidate: secondCandidate)
      let firstRequest = try XCTUnwrap(firstRequestValue)
      let secondRequest = try XCTUnwrap(secondRequestValue)
      let firstApproval = await probe.fakeProof(for: first)
      let secondApproval = await probe.fakeProof(for: second)
      async let firstResult = probe.confirm(firstRequest, origin: firstApproval, approved: true)
      async let secondResult = probe.confirm(secondRequest, origin: secondApproval, approved: true)
      let results = await [firstResult, secondResult]
      XCTAssertEqual(results.filter { $0 }.count, 1)
      let owner = await probe.owner(of: candidate)
      XCTAssertTrue(owner == firstAccount || owner == secondAccount)
      let firstOwner = await probe.owner(of: first)
      let secondOwner = await probe.owner(of: second)
      XCTAssertEqual(firstOwner, firstAccount)
      XCTAssertEqual(secondOwner, secondAccount)
      let otherAccount = owner == firstAccount ? secondAccount : firstAccount
      let otherIdentity = owner == firstAccount ? second : first
      let current = await probe.fakeProof(for: otherIdentity)
      let claimed = await probe.fakeProof(for: candidate)
      let duplicate = await probe.propose(
        account: otherAccount, current: current, candidate: claimed)
      XCTAssertNil(duplicate)
    }

    func testOldCandidateProofAndProposalCannotReviveAfterAnotherLinkAndUnlink() async throws {
      let probe = SyntheticIdentityLinkProbe()
      let first = SyntheticIdentityLinkProbe.Identity(provider: .apple, subject: UUID())
      let second = SyntheticIdentityLinkProbe.Identity(provider: .apple, subject: UUID())
      let candidate = SyntheticIdentityLinkProbe.Identity(provider: .google, subject: UUID())
      let firstCreate = await probe.fakeProof(for: first)
      let secondCreate = await probe.fakeProof(for: second)
      let firstValue = await probe.create(origin: firstCreate)
      let secondValue = await probe.create(origin: secondCreate)
      let firstAccount = try XCTUnwrap(firstValue)
      let secondAccount = try XCTUnwrap(secondValue)
      let firstCurrent = await probe.fakeProof(for: first)
      let firstCandidate = await probe.fakeProof(for: candidate)
      let oldCandidate = await probe.fakeProof(for: candidate)
      let secondCurrent = await probe.fakeProof(for: second)
      let secondCandidate = await probe.fakeProof(for: candidate)
      let firstValueRequest = await probe.propose(
        account: firstAccount, current: firstCurrent, candidate: firstCandidate)
      let secondValueRequest = await probe.propose(
        account: secondAccount, current: secondCurrent, candidate: secondCandidate)
      let firstRequest = try XCTUnwrap(firstValueRequest)
      let secondRequest = try XCTUnwrap(secondValueRequest)

      let secondApproval = await probe.fakeProof(for: second)
      let linked = await probe.confirm(secondRequest, origin: secondApproval, approved: true)
      XCTAssertTrue(linked)
      let unlinkProof = await probe.fakeProof(for: second)
      let unlinked = await probe.unlink(
        account: secondAccount, identity: candidate, origin: unlinkProof)
      XCTAssertTrue(unlinked)
      let firstApproval = await probe.fakeProof(for: first)
      let staleProposal = await probe.confirm(firstRequest, origin: firstApproval, approved: true)
      XCTAssertFalse(staleProposal)
      let current = await probe.fakeProof(for: first)
      let staleProof = await probe.propose(
        account: firstAccount, current: current, candidate: oldCandidate)
      XCTAssertNil(staleProof)
      let owner = await probe.owner(of: candidate)
      XCTAssertNil(owner)
      let freshCurrent = await probe.fakeProof(for: first)
      let freshCandidate = await probe.fakeProof(for: candidate)
      let freshValue = await probe.propose(
        account: firstAccount, current: freshCurrent, candidate: freshCandidate)
      let freshRequest = try XCTUnwrap(freshValue)
      let freshApproval = await probe.fakeProof(for: first)
      let freshAccepted = await probe.confirm(freshRequest, origin: freshApproval, approved: true)
      XCTAssertTrue(freshAccepted)
    }
  }
#endif
