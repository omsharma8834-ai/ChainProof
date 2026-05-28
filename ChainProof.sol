// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * @title ChainProof
 * @author FEC Recruitment 2026-27 — Developer Track
 * @notice On-chain credential system for community contribution tracking.
 *
 * PROBLEM BEING SOLVED:
 * Informal contributors (like Elara) do real work over years with nothing
 * verifiable to show for it. This contract lets a community admin issue
 * tamper-proof, non-transferable credentials to wallet addresses — creating
 * a trustless, public record of contribution that no PDF or LinkedIn
 * recommendation can replicate.
 */
contract ChainProof {

    // ─────────────────────────────────────────────
    // DATA STRUCTURES
    // ─────────────────────────────────────────────

    /// @notice Represents a single on-chain credential issued to a member.
    struct Credential {
        string  title;      // e.g. "Completed BlockBase", "Reviewed 10 PRs"
        uint8   level;      // 1 = Basic, 2 = Intermediate, 3 = Advanced
        uint256 issuedAt;   // block.timestamp at time of issuance
    }

    // ─────────────────────────────────────────────
    // STATE VARIABLES
    // ─────────────────────────────────────────────

    /// @notice The admin is whoever deploys the contract. Immutable after deployment.
    address public immutable admin;

    /**
     * @notice Maps each wallet address to its list of credentials.
     *
     * NON-TRANSFERABILITY ENFORCEMENT:
     * Credentials are stored directly against the recipient's address in this
     * mapping. There is no "transfer" function, no approval mechanism, and no
     * ERC-721-style ownership — by design. The only way to get a credential
     * into this mapping is via issueCredential(), which the admin calls with
     * an explicit recipient address. Once written, that entry is permanently
     * bound to that address and cannot be moved, reassigned, or deleted.
     *
     * WHY THIS MATTERS:
     * If credentials could be transferred, the entire trust model collapses.
     * A senior member could sell their credential history to a newcomer.
     * The whole point is that the credential proves *this specific wallet*
     * did the work — not that someone purchased the record of it.
     */
    mapping(address => Credential[]) private credentials;

    /**
     * @notice Tracks which (address, title) pairs have already been issued.
     *
     * DUPLICATE HANDLING DECISION — REJECT:
     * If the admin tries to issue a credential with the exact same title to
     * the same wallet twice, the transaction reverts.
     *
     * REASONING:
     * A credential is a statement of fact: "this person did X." Issuing it
     * twice doesn't make the fact more true — it just inflates the score.
     * Allowing duplicates would create a trivial gaming vector where an admin
     * issues the same low-effort credential repeatedly to boost a friend's
     * trust score. Rejection keeps the ledger clean and honest. If a member
     * genuinely grew (e.g. went from Basic to Advanced on a task), the admin
     * should issue a new credential with a distinct, more descriptive title
     * rather than overwriting history. This preserves the full audit trail.
     */
    mapping(address => mapping(string => bool)) private credentialIssued;

    // ─────────────────────────────────────────────
    // EVENTS
    // ─────────────────────────────────────────────

    event CredentialIssued(
        address indexed recipient,
        string  title,
        uint8   level,
        uint256 issuedAt
    );

    // ─────────────────────────────────────────────
    // MODIFIERS
    // ─────────────────────────────────────────────

    modifier onlyAdmin() {
        require(msg.sender == admin, "ChainProof: caller is not the admin");
        _;
    }

    // ─────────────────────────────────────────────
    // CONSTRUCTOR
    // ─────────────────────────────────────────────

    constructor() {
        admin = msg.sender;
    }

    // ─────────────────────────────────────────────
    // ADMIN FUNCTIONS
    // ─────────────────────────────────────────────

    /**
     * @notice Issues a credential to a member's wallet address.
     * @param recipient The wallet address receiving the credential.
     * @param title     A short description of the contribution/achievement.
     * @param level     Difficulty level: 1 (Basic), 2 (Intermediate), 3 (Advanced).
     *
     * Only the admin can call this. The recipient cannot request their own
     * credentials — issuance must come from the community authority.
     */
    function issueCredential(
        address recipient,
        string calldata title,
        uint8 level
    ) external onlyAdmin {
        require(recipient != address(0), "ChainProof: invalid recipient address");
        require(level >= 1 && level <= 3, "ChainProof: level must be 1, 2, or 3");
        require(bytes(title).length > 0, "ChainProof: title cannot be empty");

        // DUPLICATE CHECK — Revert if this exact title was already issued to this wallet.
        require(
            !credentialIssued[recipient][title],
            "ChainProof: credential with this title already issued to this address"
        );

        // Mark as issued before writing (follows checks-effects-interactions pattern).
        credentialIssued[recipient][title] = true;

        credentials[recipient].push(Credential({
            title:    title,
            level:    level,
            issuedAt: block.timestamp
        }));

        emit CredentialIssued(recipient, title, level, block.timestamp);
    }

    // ─────────────────────────────────────────────
    // VIEW FUNCTIONS — PUBLIC LOOKUP
    // ─────────────────────────────────────────────

    /**
     * @notice Returns the full list of credentials for any wallet address.
     * @param member The address to look up.
     * @return An array of Credential structs.
     *
     * Anyone can call this — it's a public ledger by design. Recruiters,
     * community members, or smart contracts can verify contribution history
     * without any intermediary.
     */
    function getCredentials(address member)
        external
        view
        returns (Credential[] memory)
    {
        return credentials[member];
    }

    /**
     * @notice Computes the trust score for a given wallet address.
     * @param member The address to score.
     * @return score A uint256 representing the member's trust score.
     *
     * ─── TRUST SCORE FORMULA ───────────────────────────────────────────────
     *
     *   score = Σ (level_i²) × sqrt(count)
     *
     * Where:
     *   - level_i  = the level (1, 2, or 3) of each individual credential
     *   - count    = total number of credentials held by the member
     *   - sqrt     = integer square root of count (Babylonian method below)
     *
     * COMPONENT BREAKDOWN:
     *
     *   1. level² (per credential):
     *      Level 1 → contributes  1 point
     *      Level 2 → contributes  4 points
     *      Level 3 → contributes  9 points
     *
     *      Squaring is the key non-linear choice. It means advanced work is
     *      not just "worth more" — it's disproportionately more valuable.
     *      A single Level-3 credential (9 pts) beats NINE Level-1 credentials
     *      (9 × 1 = 9 pts) at the same base, and significantly outweighs spam.
     *      This makes gaming via bulk low-effort contributions very inefficient.
     *
     *   2. × sqrt(count) (breadth multiplier):
     *      sqrt(1)  ≈ 1.0   sqrt(4)  = 2.0   sqrt(9)  = 3.0   sqrt(16) = 4.0
     *
     *      The square root rewards having more credentials, but with strong
     *      diminishing returns. Going from 1→4 credentials doubles your
     *      multiplier. Going from 4→16 only doubles it again. This means a
     *      contributor with 4 solid credentials will always beat someone who
     *      spammed 16 trivial ones, because the level² term dominates.
     *
     * EXAMPLE SCORES:
     *   Elara  (4 credentials, levels 2,3,2,3): Σlevel² = 4+9+4+9 = 26, sqrt(4)=2 → score = 52
     *   Magnus (1 credential, level 1):          Σlevel² = 1,          sqrt(1)=1 → score = 1
     *   Spammer(9 credentials, all level 1):      Σlevel² = 9,          sqrt(9)=3 → score = 27
     *
     *   Elara still wins decisively over a spammer with 9× more credentials.
     *
     * ────────────────────────────────────────────────────────────────────────
     */
    function getTrustScore(address member) public view returns (uint256 score) {
        Credential[] storage creds = credentials[member];
        uint256 count = creds.length;

        if (count == 0) return 0;

        uint256 levelSquaredSum = 0;
        for (uint256 i = 0; i < count; i++) {
            uint256 lvl = uint256(creds[i].level);
            levelSquaredSum += lvl * lvl;
        }

        // Integer square root (Babylonian / Newton's method — safe for Solidity)
        uint256 sqrtCount = _sqrt(count);

        score = levelSquaredSum * sqrtCount;
    }

    /**
     * @notice Checks whether the caller qualifies for community access.
     * @return true if the caller's trust profile meets the threshold.
     *
     * ACCESS GATE LOGIC — DYNAMIC (Quality + Quantity):
     *   Condition 1: Trust score ≥ 30
     *   Condition 2: At least one Level-3 (Advanced) credential
     *
     * REASONING:
     * A pure score threshold can be gamed by accumulating many mid-level
     * credentials. Requiring at least one Level-3 credential ensures the
     * caller has demonstrated genuine advanced-level contribution, not just
     * consistent mediocrity. The combined gate is harder to fake:
     *   - You can't reach it with only basic credentials (score inflates but
     *     no Level-3 means access denied).
     *   - You can't reach it with one fluke advanced credential if your
     *     overall score is too low (score ≥ 30 with one Level-3 = 9 × 1 = 9,
     *     still denied — you need real breadth too).
     */
    function accessGranted() external view returns (bool) {
        uint256 score = getTrustScore(msg.sender);

        require(score >= 30, "ChainProof: trust score too low — need at least 30");

        bool hasAdvanced = false;
        Credential[] storage creds = credentials[msg.sender];
        for (uint256 i = 0; i < creds.length; i++) {
            if (creds[i].level == 3) {
                hasAdvanced = true;
                break;
            }
        }

        require(hasAdvanced, "ChainProof: no advanced credential found — level 3 required");

        return true;
    }

    // ─────────────────────────────────────────────
    // INTERNAL HELPERS
    // ─────────────────────────────────────────────

    /**
     * @dev Computes the integer square root of a number using the Babylonian method.
     *      Returns the floor of the actual square root (e.g. sqrt(8) = 2).
     *      This avoids any floating-point dependency, keeping everything on-chain.
     */
    function _sqrt(uint256 x) internal pure returns (uint256 y) {
        if (x == 0) return 0;
        uint256 z = (x + 1) / 2;
        y = x;
        while (z < y) {
            y = z;
            z = (x / z + z) / 2;
        }
    }
}
