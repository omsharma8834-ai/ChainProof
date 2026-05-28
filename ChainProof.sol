// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

contract ChainProof {

    struct Credential {
        string title;
        uint8 level; // 1 = basic, 2 = intermediate, 3 = advanced
        uint256 issuedAt;
    }

    address public admin;

    // storing credentials for each address
    // credentials are stored against the wallet address directly
    // so there is no way to transfer them to someone else
    mapping(address => Credential[]) private credentials;

    // to check if same title was already given to same address
    mapping(address => mapping(string => bool)) private alreadyIssued;

    event CredentialIssued(address recipient, string title, uint8 level, uint256 issuedAt);

    constructor() {
        admin = msg.sender;
    }

    modifier onlyAdmin() {
        require(msg.sender == admin, "only admin can do this");
        _;
    }

    function issueCredential(address recipient, string calldata title, uint8 level) external onlyAdmin {
        require(recipient != address(0), "invalid address");
        require(level >= 1 && level <= 3, "level should be 1, 2 or 3");
        require(bytes(title).length > 0, "title cant be empty");

        // if same title already issued to this person, reject it
        // i decided to reject duplicates because issuing same thing twice
        // doesnt make sense and could be misused to increase score
        require(!alreadyIssued[recipient][title], "this credential was already issued to this address");

        alreadyIssued[recipient][title] = true;

        credentials[recipient].push(Credential({
            title: title,
            level: level,
            issuedAt: block.timestamp
        }));

        emit CredentialIssued(recipient, title, level, block.timestamp);
    }

    // anyone can see credentials of any address
    function getCredentials(address member) external view returns (Credential[] memory) {
        return credentials[member];
    }

    // trust score formula: sum of (level squared) multiplied by sqrt of total count
    // i squared the levels so that higher level credentials matter a lot more
    // level 1 gives 1 point, level 2 gives 4, level 3 gives 9
    // then i multiply by sqrt(count) so having more credentials helps
    // but with diminishing returns so spamming basic ones doesnt work
    function getTrustScore(address member) public view returns (uint256 score) {
        Credential[] storage creds = credentials[member];
        uint256 count = creds.length;

        if (count == 0) return 0;

        uint256 total = 0;
        for (uint256 i = 0; i < count; i++) {
            uint256 lvl = uint256(creds[i].level);
            total += lvl * lvl;
        }

        score = total * _sqrt(count);
    }

    // access is only given if score is 30 or more AND person has atleast one level 3 credential
    // just having high score isnt enough, they need to have done something advanced
    function accessGranted() external view returns (bool) {
        uint256 score = getTrustScore(msg.sender);
        require(score >= 30, "ChainProof: trust score too low - need at least 30");

        bool hasAdvanced = false;
        Credential[] storage creds = credentials[msg.sender];
        for (uint256 i = 0; i < creds.length; i++) {
            if (creds[i].level == 3) {
                hasAdvanced = true;
                break;
            }
        }

        require(hasAdvanced, "ChainProof: no advanced credential found - level 3 required");
        return true;
    }

    // babylonian method for square root, found this online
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
