// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title Anti-Fake Product & Medicine Verification System
/// @notice Manufacturers register batches; anyone can verify by ID/hash.
/// @dev Uses minimal access control: contract owner registers manufacturers.

contract AntiFakeProduct {
    address public owner;

    constructor() {
        owner = msg.sender;
    }

    enum Status { Unknown, Active, Recalled, Expired }

    struct Batch {
        address manufacturer;
        string productName;
        string batchNumber;   // manufacturer batch number
        string ipfsHash;      // optional: IPFS hash of product metadata/leaflet
        uint256 mfgTimestamp; // block.timestamp when registered
        uint256 expiryTimestamp; // 0 if not set
        Status status;
        bool exists;
    }

    // manufacturer address => allowed (can register batches)
    mapping(address => bool) public authorizedManufacturer;

    // global unique id (string) => Batch
    mapping(string => Batch) private batches;

    // Events
    event ManufacturerAuthorized(address indexed manufacturer, bool authorized);
    event BatchRegistered(string indexed globalId, address indexed manufacturer);
    event BatchRecalled(string indexed globalId, address indexed by);
    event BatchStatusUpdated(string indexed globalId, Status newStatus);

    // Modifiers
    modifier onlyOwner() {
        require(msg.sender == owner, "Only owner");
        _;
    }

    modifier onlyManufacturer() {
        require(authorizedManufacturer[msg.sender], "Not authorized manufacturer");
        _;
    }

    // Owner can authorize manufacturers (could be org admin)
    function setManufacturerAuthorization(address manufacturer, bool allowed) external onlyOwner {
        authorizedManufacturer[manufacturer] = allowed;
        emit ManufacturerAuthorized(manufacturer, allowed);
    }

    /// @notice Register a new batch; globalId must be unique (e.g., productID|batchNumber)
    /// @param globalId unique string id used for verification (ex: "PROD123|BATCH001")
    /// @param productName human readable product name
    /// @param batchNumber manufacturer batch number
    /// @param ipfsHash optional IPFS hash of certificate/metadata
    /// @param expiryTimestamp unix timestamp of expiry (0 if none)
    function registerBatch(
        string calldata globalId,
        string calldata productName,
        string calldata batchNumber,
        string calldata ipfsHash,
        uint256 expiryTimestamp
    ) external onlyManufacturer {
        require(!batches[globalId].exists, "Batch already registered");

        batches[globalId] = Batch({
            manufacturer: msg.sender,
            productName: productName,
            batchNumber: batchNumber,
            ipfsHash: ipfsHash,
            mfgTimestamp: block.timestamp,
            expiryTimestamp: expiryTimestamp,
            status: Status.Active,
            exists: true
        });

        emit BatchRegistered(globalId, msg.sender);
    }

    /// @notice Verify batch by globalId
/// @return manufacturer Address of the manufacturer
/// @return productName Human-readable product name
/// @return batchNumber Manufacturer's batch number
/// @return ipfsHash IPFS hash of metadata (if any)
/// @return mfgTimestamp Block timestamp when registered
/// @return expiryTimestamp Expiry timestamp (0 if none)
/// @return status Current batch status (Active/Recalled/Expired)
    function verifyBatch(string calldata globalId)
        external
        view
        returns (
            address manufacturer,
            string memory productName,
            string memory batchNumber,
            string memory ipfsHash,
            uint256 mfgTimestamp,
            uint256 expiryTimestamp,
            Status status
        )
    {
        Batch memory b = batches[globalId];
        require(b.exists, "Batch not found");

        // if expiryTimestamp exists and is in the past, consider status Expired
        if (b.expiryTimestamp != 0 && block.timestamp > b.expiryTimestamp) {
            return (b.manufacturer, b.productName, b.batchNumber, b.ipfsHash, b.mfgTimestamp, b.expiryTimestamp, Status.Expired);
        }

        return (b.manufacturer, b.productName, b.batchNumber, b.ipfsHash, b.mfgTimestamp, b.expiryTimestamp, b.status);
    }

    /// @notice Owner OR manufacturer can recall a batch (mark as Recalled)
    function recallBatch(string calldata globalId) external {
        Batch storage b = batches[globalId];
        require(b.exists, "Batch not found");
        require(msg.sender == owner || msg.sender == b.manufacturer, "Only owner or manufacturer");

        b.status = Status.Recalled;
        emit BatchRecalled(globalId, msg.sender);
    }

    /// @notice Owner can set status manually (Active/Expired/Recalled). For admin corrections.
    function setBatchStatus(string calldata globalId, Status newStatus) external onlyOwner {
        Batch storage b = batches[globalId];
        require(b.exists, "Batch not found");
        b.status = newStatus;
        emit BatchStatusUpdated(globalId, newStatus);
    }

    /// @notice Check existence quickly
    function isBatchRegistered(string calldata globalId) external view returns (bool) {
        return batches[globalId].exists;
    }
}
