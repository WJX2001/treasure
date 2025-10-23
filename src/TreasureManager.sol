// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;

import "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/access/AccessControlUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/utils/ReentrancyGuardUpgradeable.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";

import "./interface/ITreasureManager.sol";

contract TreasureManager is
    Initializable,
    OwnableUpgradeable,
    AccessControlUpgradeable,
    ReentrancyGuardUpgradeable,
    ITreasureManager
{
    using SafeERC20 for IERC20;

    // 社区约定俗称的占位符，用来表示以太坊原生货币 ETH
    address public constant ethAddress =
        address(0xEeeeeEeeeEeEeeEeEeEeeEEEeeeeEeeeeeeeEEeE);

    // 负责奖励发放的管理员地址
    address public treasureManager;
    // 负责资金提现的管理员地址
    address public withdrawManager;

    // 白名单 存储允许领取奖励的 Token 地址 （包含ETH）
    address[] public tokenWhiteList;

    // 余额映射
    mapping(address => uint256) public tokenBalances;
    // 合约里每种 Token 的余额
    mapping(address => mapping(address => uint256)) public userRewardAmounts;

    error IsZeroAddress();

    event DepositToken(
        address indexed tokenAddress,
        address indexed sender,
        uint256 amount
    );

    event GrantRewardTokenAmount(
        address indexed tokenAddress,
        address granter,
        uint256 amount
    );

    event WithdrawToken(
        address indexed tokenAddress,
        address sender,
        address withdrawAddress,
        uint256 amount
    );

    event WithdrawManagerUpdate(
        address indexed withdrawManager
    );

    modifier onlyTreasureManager() {
        require(
            msg.sender == address(treasureManager),
            "TreasureManager.onlyTreasureManager"
        );
        _;
    }

    modifier onlyWithdrawManager() {
        require(
            msg.sender == address(withdrawManager),
            "TreasureManager.onlyWithdrawer"
        );
        _;
    }

    receive() external payable {
        depositETH();
    }

    function initialize(
        address _initialOwner,
        address _treasureManager,
        address _withdrawManager
    ) public initializer {
        treasureManager = _treasureManager;
        withdrawManager = _withdrawManager;
        // 把合约的所有权转移到 _initialOwner 这个地址
        _transferOwnership(_initialOwner);
    }

    /**
     * 接收ETH 允许直接转 ETH 到合约
     * nonReentrant 是一个修饰器，防止重入攻击
     */
    function depositETH() public payable nonReentrant returns (bool) {
        tokenBalances[ethAddress] += msg.value;
        emit DepositToken(ethAddress, msg.sender, msg.value);
        return true;
    }

    // 接收 ERC20
    function depositERC20(
        IERC20 tokenAddress,
        uint256 amount
    ) external returns (bool) {
        tokenBalances[address(tokenAddress)] += amount;
        // 从用户转 ERC20 到合约
        tokenAddress.safeTransferFrom(msg.sender, address(this), amount);
        emit DepositToken(address(tokenAddress), msg.sender, amount);
        return true;
    }

    // 奖励发放
    function grantRewards(
        address tokenAddress,
        address granter,
        uint256 amount
    ) external onlyTreasureManager {
        require(
            address(tokenAddress) != address(0) && granter != address(0),
            "Invalid address"
        );
        userRewardAmounts[granter][address(tokenAddress)] += amount;
        emit GrantRewardTokenAmount(address(tokenAddress), granter, amount);
    }

    /**
     * 一键领取自己所有奖励
     * 当平台给用户发放了奖励（通过 grantRewards），这些奖励会先存在合约里，而不是立即转给用户
     * 用户可以通过调用 claimAllTokens 一次性领取所有奖励
     */
    function claimAllTokens() external {
        for (uint256 i = 0; i < tokenWhiteList.length; i++) {
            address tokenAddress = tokenWhiteList[i];
            uint256 rewardAmount = userRewardAmounts[msg.sender][tokenAddress];
            if (rewardAmount > 0) {
                // 更新用户奖励记录
                userRewardAmounts[msg.sender][tokenAddress] = 0;
                // 更新合约余额
                tokenBalances[tokenAddress] -= rewardAmount;
                if (tokenAddress == ethAddress) {
                    (bool success, ) = msg.sender.call{value: rewardAmount}("");
                    require(success, "ETH transfer failed");
                } else {
                    IERC20(tokenAddress).safeTransfer(msg.sender, rewardAmount);
                }
            }
        }
    }

    function claimToken(address tokenAddress) external {
        require(tokenAddress != address(0), "Invalid token address");
        uint256 rewardAmount = userRewardAmounts[msg.sender][tokenAddress];
        require(rewardAmount > 0, "No reward available");

        userRewardAmounts[msg.sender][tokenAddress] = 0;
        tokenBalances[tokenAddress] -= rewardAmount;
        if (tokenAddress == ethAddress) {
            (bool success, ) = msg.sender.call{value: rewardAmount}("");
            require(success, "ETH transfer failed");
        } else {
            IERC20(tokenAddress).safeTransfer(msg.sender, rewardAmount);
        }
    }

    /**
     * 管理员提现资金（ETH）
     */
    function withdrawETH(
        address payable withdrawAddress,
        uint256 amount
    ) external payable onlyWithdrawManager returns (bool) {
        require(
            address(this).balance >= amount,
            "Insufficient ETH balance in contract"
        );
        (bool success, ) = withdrawAddress.call{value: amount}("");
        if (!success) {
            return false;
        }

        tokenBalances[ethAddress] -= amount;

        emit WithdrawToken(ethAddress, msg.sender, withdrawAddress, amount);
        return true;
    }

    function withdrawERC20(
        IERC20 tokenAddress,
        address withdrawAddress,
        uint256 amount
    ) external onlyWithdrawManager returns (bool) {
        require(
            tokenBalances[address(tokenAddress)] >= amount,
            "Insufficient token balance in contract"
        );
        tokenAddress.safeTransfer(withdrawAddress, amount);
        tokenBalances[address(tokenAddress)] -= amount;

        emit WithdrawToken(
            address(tokenAddress),
            msg.sender,
            withdrawAddress,
            amount
        );
        return true;
    }

    function setTokenWhiteList(
        address tokenAddress
    ) external onlyTreasureManager {
        if (tokenAddress == address(0)) {
            revert IsZeroAddress();
        }
        tokenWhiteList.push(tokenAddress);
    }

    

     function setWithdrawManager(address _withdrawManager) external onlyOwner {
        withdrawManager = _withdrawManager;
        emit WithdrawManagerUpdate(
            withdrawManager
        );
    }

    function queryRewards(address _tokenAddress) public view returns (uint256) {
        return userRewardAmounts[msg.sender][_tokenAddress];
    }

    function getTokenWhiteList() external view returns (address[] memory) {
        return tokenWhiteList;
    }

    // // V2 版本加的代码
    // function getValue() external pure returns(uint256) {
    //     return 10000;
    // }

    // function getValueV2() external pure returns(uint256) {
    //     return 10000;
    // }
    
}
