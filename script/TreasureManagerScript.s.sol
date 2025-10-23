// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {Script, console} from "forge-std/Script.sol";
import {TreasureManager} from "../src/TreasureManager.sol";

import "forge-std/Vm.sol";
import "@openzeppelin/contracts/proxy/transparent/ProxyAdmin.sol";
import "@openzeppelin/contracts/proxy/transparent/TransparentUpgradeableProxy.sol";

import "../src/TreasureManager.sol";
import "../test/EmptyContract.t.sol";

contract TreasureManagerScript is Script {
    EmptyContract public emptyContract;
    TreasureManager public treasureManager;
    TreasureManager public treasureManagerImplementation;
    ProxyAdmin public treasureManagerProxyAdmin;

    function run() public {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployerAddress = vm.addr(deployerPrivateKey); 
        vm.startBroadcast(deployerPrivateKey);
        // 部署一个空的合约，用于占位合约
        emptyContract = new EmptyContract();

        TransparentUpgradeableProxy proxyTreasureManager = new TransparentUpgradeableProxy(
            address(emptyContract), // 初始逻辑合约（先用空合约占位）
            deployerAddress, // 代理合约管理员地址
            "" // 初始化调用数据（暂时不调用初始化函数）
        );

        treasureManager = TreasureManager(
            payable(address(proxyTreasureManager))
        );

        // 部署了一个新的合约
        treasureManagerImplementation = new TreasureManager();
        treasureManagerProxyAdmin = ProxyAdmin(
            // 获取代理合约的管理员地址
            getProxyAdminAddress(address(proxyTreasureManager))
        );
        // 升级代理合约+初始化
        treasureManagerProxyAdmin.upgradeAndCall(
            ITransparentUpgradeableProxy(address(treasureManager)),
            address(treasureManagerImplementation),
            // 合约初始化
            abi.encodeWithSelector(
                TreasureManager.initialize.selector,
                msg.sender,
                msg.sender,
                msg.sender
            )
        );

        console.log("address=====", address(treasureManager));
        console.log(
            "treasureManagerProxyAdmin=====",
            address(treasureManagerProxyAdmin)
        );

        vm.stopBroadcast();
    }

    function getProxyAdminAddress(
        address proxy
    ) internal view returns (address) {
        address CHEATCODE_ADDRESS = 0x7109709ECfa91a80626fF3989D68f67F5b1DD12D;
        Vm vm = Vm(CHEATCODE_ADDRESS);

        bytes32 adminSlot = vm.load(proxy, ERC1967Utils.ADMIN_SLOT);
        return address(uint160(uint256(adminSlot)));
    }
}
