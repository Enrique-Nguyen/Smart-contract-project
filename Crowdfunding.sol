// SPDX-License-Identifier: MIT
pragma solidity ^0.8.34;

contract Crowdfunding {
    address public immutable owner; // Địa chỉ ví của người tạo chiến dịch
    uint256 public immutable goal; // Mục tiêu gọi vốn (tính bằng wei)
    uint256 public immutable deadline; // Thời điểm kết thúc chiến dịch

    uint256 public totalRaised; // Tổng số tiền đã huy động được
    bool public claimed; // Đánh dấu owner đã rút tiền hay chưa
    bool public cancelled; // Đánh dấu chiến dịch đã bị owner hủy hay chưa
    mapping(address => uint256) public contributions; // Lưu số tiền mỗi địa chỉ ví đã đóng góp

    // 3 sự kiện tương ứng với 3 hành động làm thay đổi tiền trong contract
    event Contributed(address indexed contributor, uint256 amount);
    event Withdrawn(address indexed owner, uint256 amount);
    event Refunded(address indexed contributor, uint256 amount);
    // Sự kiện khi owner hủy chiến dịch
    event Cancelled(address indexed owner, uint256 totalRaised);

    // Modifier này gắn vào withdraw() và cancel() để chặn người lạ gọi
    modifier onlyOwner() {
        require(msg.sender == owner, "Chi nguoi so huu moi dung duoc ham nay");
        _;
    }

    constructor(uint256 _goal, uint256 _durationInSeconds) {
        require(_goal > 0, "So tien muc tieu phai lon hon 0");
        require(_durationInSeconds > 0, "Thoi gian chien dich phai lon hon 0"); // Thời gian kéo dài của chiến dịch tính bằng giây

        owner = msg.sender;
        goal = _goal;
        deadline = block.timestamp + _durationInSeconds;
    }

    function contribute() external payable { // Hàm đóng góp tiền cho chiến dịch
        require(!cancelled, "Chien dich da bi huy");
        require(block.timestamp < deadline, "Chien dich da ket thuc");
        require(msg.value > 0, "Ban phai dong gop so tien lon hon 0");

        contributions[msg.sender] += msg.value;
        totalRaised += msg.value;

        emit Contributed(msg.sender, msg.value);
    }

    function withdraw() external onlyOwner { // Hàm này chỉ cho phép owner rút toàn bộ quỹ khi chiến dịch đã hết hạn và đạt mục tiêu
        require(!cancelled, "Chien dich da bi huy");
        require(block.timestamp >= deadline, "Chien dich chua ket thuc");
        require(totalRaised >= goal, "Chua dat muc tieu");
        require(!claimed, "Quy da duoc rut");

        claimed = true;
        uint256 amount = address(this).balance;

        (bool success, ) = payable(owner).call{value: amount}("");
        require(success, "Giao dich that bai");

        emit Withdrawn(owner, amount);
    }

    function refund() external { // Hàm này cho phép từng người đóng góp tự rút lại đúng số tiền họ đã góp nếu chiến dịch bị hủy, hoặc đã hết hạn nhưng không đạt mục tiêu
        if (!cancelled) { // Chiến dịch bị hủy thì được hoàn tiền ngay, không cần chờ hết hạn
            require(block.timestamp >= deadline, "Chien dich chua ket thuc");
            require(totalRaised < goal, "Da dat muc tieu, ban khong the yeu cau hoan tien");
        }

        uint256 contributedAmount = contributions[msg.sender];
        require(contributedAmount > 0, "Chua co dong gop nao de hoan tien");

        contributions[msg.sender] = 0;

        (bool success, ) = payable(msg.sender).call{value: contributedAmount}("");
        require(success, "Hoan tien that bai");

        emit Refunded(msg.sender, contributedAmount);
    }

    function cancel() external onlyOwner { // Owner hủy chiến dịch khi còn hạn và chưa đạt mục tiêu, sau đó người góp được hoàn tiền ngay
        require(!cancelled, "Chien dich da bi huy truoc do");
        require(block.timestamp < deadline, "Chien dich da ket thuc");
        require(totalRaised < goal, "Da dat muc tieu, khong the huy");

        cancelled = true;

        emit Cancelled(owner, totalRaised);
    }

    function getTimeLeft() external view returns (uint256) { // Xem số giây còn lại
        if (block.timestamp >= deadline) {
            return 0;
        }
        return deadline - block.timestamp;
    }

    function getContractBalance() external view returns (uint256) { // Xem số ETH thực tế đang giữ trong contract
        return address(this).balance;
    }

    function isGoalReached() external view returns (bool) { // Kiểm tra đã đạt mục tiêu chưa
        return totalRaised >= goal;
    }
}
