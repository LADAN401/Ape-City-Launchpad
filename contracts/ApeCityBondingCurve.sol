
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@uniswap/v3-periphery/contracts/interfaces/INonfungiblePositionManager.sol";
import "@uniswap/v3-core/contracts/libraries/TickMath.sol";
import "@openzeppelin/contracts/security/ReentrancyGuard.sol";

contract ApeCityLaunchpad is ReentrancyGuard {
    address public immutable POSITION_MANAGER = 0x03a520b32C04BF3bEEf7BEb72E919cf822Ed34f1; // Base Uniswap V3
    address public immutable WETH = 0x4200000000000000000000000000000000000006;
    address public immutable PLATFORM_OWNER;

    uint24 public constant FEE_TIER = 3000; // 0.3% – best for memecoins on Base

    // Migration settings (tuned like successful Base launchpads)
    uint256 public constant MIGRATION_THRESHOLD = 4.2 ether;   // Trigger migration
    uint256 public constant LP_ETH_AMOUNT = 4 ether;           // Goes to Uniswap LP
    uint256 public constant CREATOR_REWARD = 0.1 ether;        // Creator gets this
    uint256 public constant PLATFORM_FEE = 0.1 ether;          // You get this

    struct TokenData {
        address creator;
        uint256 totalSupply;
        bool migrated;
    }

    mapping(address => TokenData) public tokenInfo;
    address[] public allLaunchedTokens;

    event TokenLaunched(address indexed token, address creator, string name, string symbol);
    event Bought(address indexed token, address buyer, uint256 ethAmount, uint256 tokenAmount);
    event Migrated(address indexed token, uint256 positionId);

    constructor() {
        PLATFORM_OWNER = msg.sender; // Your wallet: 0xf76ac3028061a556db5551fd537c02cfeb3bf447
    }

    // Launch a new memecoin – FREE for creator (only gas)
    function launchToken(
        string memory name,
        string memory symbol,
        uint256 totalSupply
    ) external nonReentrant {
        require(totalSupply > 0, "Supply must be > 0");

        ApeCityToken newToken = new ApeCityToken(name, symbol, totalSupply, address(this));
        address tokenAddress = address(newToken);

        tokenInfo[tokenAddress] = TokenData({
            creator: msg.sender,
            totalSupply: totalSupply,
            migrated: false
        });

        allLaunchedTokens.push(tokenAddress);

        emit TokenLaunched(tokenAddress, msg.sender, name, symbol);
    }

    // Buy tokens during bonding curve phase
    function buy(address tokenAddress) external payable nonReentrant {
        TokenData storage data = tokenInfo[tokenAddress];
        require(data.totalSupply > 0, "Token not launched");
        require(!data.migrated, "Already migrated");
        require(msg.value > 0, "Must send ETH");

        uint256 contractBalanceBefore = address(this).balance - msg.value;
        uint256 remainingTokens = ERC20(tokenAddress).balanceOf(address(this));

        // Linear bonding curve: price increases as ETH accumulates
        uint256 tokensOut = (msg.value * remainingTokens) / (contractBalanceBefore + 1 ether);

        require(tokensOut > 0, "Not enough tokens left");
        require(tokensOut <= remainingTokens, "Insufficient liquidity");

        ERC20(tokenAddress).transfer(msg.sender, tokensOut);

        emit Bought(tokenAddress, msg.sender, msg.value, tokensOut);

        // Auto-migrate when threshold reached
        if (address(this).balance >= MIGRATION_THRESHOLD) {
            _migrateToUniswap(tokenAddress);
        }
    }

    // Internal: Add liquidity to Uniswap V3 and burn LP NFT
    function _migrateToUniswap(address tokenAddress) internal {
        TokenData storage data = tokenInfo[tokenAddress];
        require(!data.migrated, "Already migrated");
        data.migrated = true;

        // Send rewards
        payable(data.creator).transfer(CREATOR_REWARD);
        payable(PLATFORM_OWNER).transfer(PLATFORM_FEE);

        ApeCityToken token = ApeCityToken(tokenAddress);
        uint256 tokenBalance = token.balanceOf(address(this));

        token.approve(POSITION_MANAGER, tokenBalance);

        address token0 = tokenAddress < WETH ? tokenAddress : WETH;
        address token1 = tokenAddress < WETH ? WETH : tokenAddress;
        uint256 amount0Desired = token0 == tokenAddress ? tokenBalance : LP_ETH_AMOUNT;
        uint256 amount1Desired = token0 == tokenAddress ? LP_ETH_AMOUNT : tokenBalance;

        INonfungiblePositionManager.MintParams memory params = INonfungiblePositionManager.MintParams({
            token0: token0,
            token1: token1,
            fee: FEE_TIER,
            tickLower: TickMath.MIN_TICK,
            tickUpper: TickMath.MAX_TICK,
            amount0Desired: amount0Desired,
            amount1Desired: amount1Desired,
            amount0Min: 0, // Add slippage protection in v2
            amount1Min: 0,
            recipient: address(0x000000000000000000000000000000000000dEaD), // Burn LP NFT
            deadline: block.timestamp + 600
        });

        (uint256 tokenId,,,) = INonfungiblePositionManager(POSITION_MANAGER).mint{value: LP_ETH_AMOUNT}(params);

        emit Migrated(tokenAddress, tokenId);
    }

    // Allow receiving ETH
    receive() external payable {}
}

contract ApeCityToken is ERC20 {
    constructor(
        string memory name,
        string memory symbol,
        uint256 totalSupply,
        address launchpad
    ) ERC20(name, symbol) {
        _mint(launchpad, totalSupply);
    }
}
