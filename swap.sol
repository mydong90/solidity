// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";


interface IERC20WithDecimals is IERC20 {
    // ERC20 必需方法
    // function totalSupply() external view returns (uint256);
    // function balanceOf(address account) external view returns (uint256);
    // function transfer(address to, uint256 amount) external returns (bool);
    // function transferFrom(address from, address to, uint256 amount) external returns (bool);
    // function approve(address spender, uint256 amount) external returns (bool);
    // function allowance(address owner, address spender) external view returns (uint256);

    // ERC20 可选方法
    function decimals() external view returns (uint8);
}

contract TokenSwap is Ownable, ReentrancyGuard {
    using SafeERC20 for IERC20;

    IERC20 public immutable tokenA;
    IERC20 public immutable tokenB;

    // rate = token smallest units per 1 USDT
    uint256 public rate;

    uint8 public immutable tokenADecimals;
    uint8 public immutable tokenBDecimals;


    event Bought(address indexed buyer, uint256 usdtAmount, uint256 tokenAmount);
    event RateUpdated(uint256 oldRate, uint256 newRate);
    event Withdraw(address indexed to, address token, uint256 amount);

    constructor(
        address _tokenA,
        address _tokenB,
        uint256 _initialRate
    ) Ownable(msg.sender) {
        require(_tokenA != address(0), "TokenA zero address");
        require(_tokenB != address(0), "TokenB zero address");

        tokenA = IERC20(_tokenA);
        tokenB = IERC20(_tokenB);

        tokenADecimals = IERC20WithDecimals(_tokenA).decimals();
        tokenBDecimals = IERC20WithDecimals(_tokenB).decimals();
        rate = _initialRate;
    }

    /**
     * @notice 兑换.
     * @param tokenAAmount Amount in USDT smallest units (e.g., 1 USDT = 1_000_000)
     */
    function swap(uint256 tokenAAmount) external nonReentrant {
        require(tokenAAmount > 0, "Zero amount");
        require(rate > 0, "Rate not set");

        // Receive USDT from user
        tokenA.safeTransferFrom(msg.sender, address(this), tokenAAmount);

        // Calculate token output
        uint256 tokenAmount = (tokenAAmount * rate) / (10 ** (tokenADecimals - tokenBDecimals));
        require(tokenAmount > 0, "Token amount zero");

        require(
            tokenB.balanceOf(address(this)) >= tokenAmount,
            "Insufficient liquidity"
        );

        // Send the tokens to the user
        tokenB.safeTransfer(msg.sender, tokenAmount);

        emit Bought(msg.sender, tokenAAmount, tokenAmount);
    }

    // Admin: update exchange rate
    function setRate(uint256 newRate) external onlyOwner {
        emit RateUpdated(rate, newRate);
        rate = newRate;
    }

    // Admin: withdraw collected USDT
    function withdrawTokenA(address to, uint256 amount) external onlyOwner {
        tokenA.safeTransfer(to, amount);
        emit Withdraw(to, address(tokenA), amount);
    }

    // Admin: withdraw leftover token liquidity
    function withdrawTokenB(address to, uint256 amount) external onlyOwner {
        tokenB.safeTransfer(to, amount);
        emit Withdraw(to, address(tokenB), amount);
    }

    // Admin: rescue other ERC20 tokens mistakenly sent to this contract
    function rescueERC20(
        address tokenAddr,
        address to,
        uint256 amount
    ) external onlyOwner {
        require(tokenAddr != address(tokenA), "Cannot rescue USDT");
        require(tokenAddr != address(tokenB), "Cannot rescue swap token");

        IERC20(tokenAddr).safeTransfer(to, amount);
        emit Withdraw(to, tokenAddr, amount);
    }
}
