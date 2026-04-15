// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

/**
 * @title LandRegistry
 * @author CS62214CA - Blockchain & Applications, VI Semester CSE
 * @notice Decentralized Land Registry System on Ethereum
 * @dev Implements land registration, ownership transfer, and verification
 */
contract LandRegistry {

    // ─────────────────────────────────────────────────────────
    //  STRUCTURES
    // ─────────────────────────────────────────────────────────

    struct Land {
        uint256 landId;
        string  location;          // Physical address / survey number
        uint256 area;              // Area in square feet
        string  landType;          // Residential / Commercial / Agricultural
        address currentOwner;
        address previousOwner;
        uint256 registrationDate;
        uint256 lastTransferDate;
        bool    isRegistered;
        bool    isVerified;
        string  documentHash;      // IPFS hash of ownership documents
    }

    struct TransferRecord {
        uint256 landId;
        address from;
        address to;
        uint256 timestamp;
        string  remarks;
    }

    // ─────────────────────────────────────────────────────────
    //  STATE VARIABLES
    // ─────────────────────────────────────────────────────────

    address public admin;
    uint256 private landCounter;

    mapping(uint256 => Land)                      public lands;
    mapping(address => uint256[])                 public ownerLands;
    mapping(uint256 => TransferRecord[])          public transferHistory;
    mapping(address => bool)                      public verifiedUsers;

    // ─────────────────────────────────────────────────────────
    //  EVENTS
    // ─────────────────────────────────────────────────────────

    event LandRegistered(
        uint256 indexed landId,
        string  location,
        address indexed owner,
        uint256 timestamp
    );

    event OwnershipTransferred(
        uint256 indexed landId,
        address indexed previousOwner,
        address indexed newOwner,
        uint256 timestamp
    );

    event LandVerified(
        uint256 indexed landId,
        address verifiedBy,
        uint256 timestamp
    );

    event UserVerified(address indexed user, uint256 timestamp);

    // ─────────────────────────────────────────────────────────
    //  MODIFIERS
    // ─────────────────────────────────────────────────────────

    modifier onlyAdmin() {
        require(msg.sender == admin, "Access denied: Admin only");
        _;
    }

    modifier onlyVerifiedUser() {
        require(verifiedUsers[msg.sender], "User not verified by admin");
        _;
    }

    modifier landExists(uint256 _landId) {
        require(lands[_landId].isRegistered, "Land not registered");
        _;
    }

    modifier onlyOwner(uint256 _landId) {
        require(lands[_landId].currentOwner == msg.sender, "Not the land owner");
        _;
    }

    // ─────────────────────────────────────────────────────────
    //  CONSTRUCTOR
    // ─────────────────────────────────────────────────────────

    constructor() {
        admin = msg.sender;
        verifiedUsers[admin] = true;
        landCounter = 0;
    }

    // ─────────────────────────────────────────────────────────
    //  ADMIN FUNCTIONS
    // ─────────────────────────────────────────────────────────

    /**
     * @notice Admin verifies a user to allow them to register/transfer land
     * @param _user Address of the user to verify
     */
    function verifyUser(address _user) external onlyAdmin {
        require(_user != address(0), "Invalid address");
        verifiedUsers[_user] = true;
        emit UserVerified(_user, block.timestamp);
    }

    /**
     * @notice Admin verifies a registered land parcel
     * @param _landId ID of the land to verify
     */
    function verifyLand(uint256 _landId) external onlyAdmin landExists(_landId) {
        lands[_landId].isVerified = true;
        emit LandVerified(_landId, msg.sender, block.timestamp);
    }

    // ─────────────────────────────────────────────────────────
    //  LAND REGISTRATION
    // ─────────────────────────────────────────────────────────

    /**
     * @notice Register a new land parcel on the blockchain
     * @param _location  Physical address or survey description
     * @param _area      Land area in square feet
     * @param _landType  Type: Residential / Commercial / Agricultural
     * @param _docHash   IPFS hash of supporting documents
     * @return landId    The newly assigned land ID
     */
    function registerLand(
        string  memory _location,
        uint256 _area,
        string  memory _landType,
        string  memory _docHash
    ) external onlyVerifiedUser returns (uint256) {
        require(bytes(_location).length > 0, "Location required");
        require(_area > 0, "Area must be positive");

        landCounter++;
        uint256 newLandId = landCounter;

        lands[newLandId] = Land({
            landId:           newLandId,
            location:         _location,
            area:             _area,
            landType:         _landType,
            currentOwner:     msg.sender,
            previousOwner:    address(0),
            registrationDate: block.timestamp,
            lastTransferDate: 0,
            isRegistered:     true,
            isVerified:       false,
            documentHash:     _docHash
        });

        ownerLands[msg.sender].push(newLandId);

        emit LandRegistered(newLandId, _location, msg.sender, block.timestamp);
        return newLandId;
    }

    // ─────────────────────────────────────────────────────────
    //  OWNERSHIP TRANSFER
    // ─────────────────────────────────────────────────────────

    /**
     * @notice Transfer ownership of a land parcel to a new owner
     * @param _landId   ID of the land
     * @param _newOwner Address of the new owner
     * @param _remarks  Transfer remarks / reason
     */
    function transferOwnership(
        uint256 _landId,
        address _newOwner,
        string  memory _remarks
    )
        external
        onlyVerifiedUser
        landExists(_landId)
        onlyOwner(_landId)
    {
        require(_newOwner != address(0),  "Invalid new owner address");
        require(_newOwner != msg.sender,  "Cannot transfer to yourself");
        require(verifiedUsers[_newOwner], "New owner not verified");
        require(lands[_landId].isVerified, "Land must be verified before transfer");

        address previousOwner = lands[_landId].currentOwner;

        // Update land record
        lands[_landId].previousOwner  = previousOwner;
        lands[_landId].currentOwner   = _newOwner;
        lands[_landId].lastTransferDate = block.timestamp;
        lands[_landId].isVerified      = false; // Needs re-verification after transfer

        // Record in transfer history
        transferHistory[_landId].push(TransferRecord({
            landId:    _landId,
            from:      previousOwner,
            to:        _newOwner,
            timestamp: block.timestamp,
            remarks:   _remarks
        }));

        // Update owner-land mappings
        ownerLands[_newOwner].push(_landId);
        _removeLandFromOwner(previousOwner, _landId);

        emit OwnershipTransferred(_landId, previousOwner, _newOwner, block.timestamp);
    }

    // ─────────────────────────────────────────────────────────
    //  VIEW / GETTER FUNCTIONS
    // ─────────────────────────────────────────────────────────

    /**
     * @notice Retrieve full details of a land parcel
     */
    function getLandDetails(uint256 _landId)
        external
        view
        landExists(_landId)
        returns (
            uint256 landId,
            string  memory location,
            uint256 area,
            string  memory landType,
            address currentOwner,
            address previousOwner,
            uint256 registrationDate,
            uint256 lastTransferDate,
            bool    isVerified,
            string  memory documentHash
        )
    {
        Land memory l = lands[_landId];
        return (
            l.landId,
            l.location,
            l.area,
            l.landType,
            l.currentOwner,
            l.previousOwner,
            l.registrationDate,
            l.lastTransferDate,
            l.isVerified,
            l.documentHash
        );
    }

    /**
     * @notice Get all land IDs owned by an address
     */
    function getLandsByOwner(address _owner)
        external view returns (uint256[] memory)
    {
        return ownerLands[_owner];
    }

    /**
     * @notice Get complete transfer history of a land parcel
     */
    function getTransferHistory(uint256 _landId)
        external
        view
        landExists(_landId)
        returns (TransferRecord[] memory)
    {
        return transferHistory[_landId];
    }

    /**
     * @notice Get total number of registered lands
     */
    function getTotalLands() external view returns (uint256) {
        return landCounter;
    }

    /**
     * @notice Check if a user is verified
     */
    function isUserVerified(address _user) external view returns (bool) {
        return verifiedUsers[_user];
    }

    // ─────────────────────────────────────────────────────────
    //  INTERNAL HELPERS
    // ─────────────────────────────────────────────────────────

    function _removeLandFromOwner(address _owner, uint256 _landId) internal {
        uint256[] storage ids = ownerLands[_owner];
        for (uint256 i = 0; i < ids.length; i++) {
            if (ids[i] == _landId) {
                ids[i] = ids[ids.length - 1];
                ids.pop();
                break;
            }
        }
    }
}
