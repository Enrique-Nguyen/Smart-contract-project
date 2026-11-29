# Bài tập lớn Chuỗi khối và công nghệ sổ cái phân tán: Hợp đồng thông minh Crowdfunding

> **Đề bài:** Viết hợp đồng thông minh "crowdfunding" có mục tiêu và hạn thời gian.
>
> **Sinh viên thực hiện:** _Nguyễn Phú Nguyên, Hà Khôi Nguyên, Trần Thế Nhân, Đoàn Xuân Nhật_

---

## 1. Giới thiệu

Crowdfunding (gọi vốn cộng đồng) là hình thức nhiều người cùng đóng góp tiền cho một dự án. Ở mô hình truyền thống, người góp tiền phải tin tưởng nền tảng trung gian sẽ giữ tiền, chuyển cho chủ dự án khi thành công, hoặc hoàn tiền khi thất bại.

Hợp đồng thông minh `Crowdfunding` thay thế bên trung gian đó bằng mã nguồn chạy trên blockchain Ethereum:

- Tiền góp được **giữ trong chính smart contract**, không ai (kể cả chủ dự án) rút được tùy ý.
- Chiến dịch có **mục tiêu** (`goal`) và **hạn chót** (`deadline`) cố định ngay khi triển khai, không thể thay đổi.
- Sau hạn chót, kết quả được quyết định tự động theo luật trong code:
  - **Đạt mục tiêu** → chủ dự án được rút toàn bộ quỹ.
  - **Không đạt mục tiêu** → mỗi người góp tự rút lại đúng số tiền mình đã góp.
- Trước hạn chót, nếu chưa đạt mục tiêu, chủ dự án có thể **hủy chiến dịch**; khi đó người góp được hoàn tiền ngay mà không phải chờ hết hạn.

## 2. Môi trường phát triển

| Thành phần | Giá trị |
| --- | --- |
| Ngôn ngữ | Solidity `^0.8.34` |
| IDE | Remix IDE (`remix.ethereum.org`) |
| Trình biên dịch | `0.8.34+commit.80d5c536` |
| Optimizer | Bật, `runs = 200` |
| Môi trường chạy thử | Remix VM (Osaka) |
| Giấy phép | MIT |

Mã nguồn: [`Crowdfunding.sol`](Crowdfunding.sol)

## 3. Thiết kế nghiệp vụ

### 3.1. Các vai trò

| Vai trò | Mô tả | Quyền |
| --- | --- | --- |
| **Owner** (chủ dự án) | Tài khoản triển khai contract | Rút quỹ khi chiến dịch thành công; hủy chiến dịch khi còn hạn và chưa đạt mục tiêu |
| **Contributor** (người góp) | Bất kỳ tài khoản nào | Góp tiền trước hạn; nhận hoàn tiền khi chiến dịch thất bại hoặc bị hủy |

### 3.2. Quy tắc nghiệp vụ

1. Khi triển khai, owner đặt mục tiêu `goal` (đơn vị **wei**) và thời lượng chiến dịch (đơn vị **giây**). Cả hai phải lớn hơn 0.
2. Trước `deadline` và khi chiến dịch chưa bị hủy, ai cũng có thể góp tiền (số tiền > 0), góp nhiều lần được cộng dồn.
3. Owner chỉ được rút khi **chiến dịch không bị hủy, đã hết hạn VÀ tổng tiền góp ≥ mục tiêu**, và chỉ rút được **một lần** (phương án A: phải chờ hết hạn mới rút, kể cả khi đã đạt mục tiêu sớm).
4. Owner được **hủy chiến dịch** khi **còn hạn VÀ tổng tiền góp < mục tiêu**, chỉ hủy được một lần và không thể hoàn tác. Sau khi hủy, không ai góp thêm được nữa.
5. Người góp được hoàn tiền khi **chiến dịch đã bị hủy** (ngay lập tức, không cần chờ hạn), hoặc khi **đã hết hạn VÀ tổng tiền góp < mục tiêu**. Mỗi người rút đúng phần của mình và chỉ một lần.
6. Nhánh thành công và nhánh thất bại/hủy loại trừ nhau: không thể vừa cho owner rút vừa cho người góp hoàn tiền.

### 3.3. Sơ đồ luồng hoạt động

```mermaid
flowchart TD
    A(["Owner triển khai contract<br/>goal, durationInSeconds"]) --> B{"Còn trong hạn?<br/>block.timestamp < deadline"}
    B -- Có --> C["Contributor gọi contribute()<br/>msg.value > 0"]
    C --> D["Cộng contributions và totalRaised<br/>emit Contributed"]
    D --> B
    B -- "Có, owner muốn dừng" --> L{"totalRaised < goal?"}
    L -- Đúng --> M["Owner gọi cancel()<br/>cancelled = true<br/>emit Cancelled"]
    L -- Sai --> X3["Revert: Da dat muc tieu, khong the huy"]
    M --> I
    B -- Hết hạn --> E{"totalRaised >= goal?"}
    E -- Đạt mục tiêu --> F["Owner gọi withdraw()"]
    F --> G{"claimed == false?"}
    G -- Đúng --> H["claimed = true<br/>chuyển toàn bộ số dư cho owner<br/>emit Withdrawn"]
    G -- Sai --> X1["Revert: Quy da duoc rut"]
    E -- Không đạt --> I["Contributor gọi refund()"]
    I --> J{"contributions > 0?"}
    J -- Có --> K["contributions = 0<br/>hoàn đúng số tiền đã góp<br/>emit Refunded"]
    J -- Không --> X2["Revert: Chua co dong gop nao de hoan tien"]
```

### 3.4. Vòng đời trạng thái

```mermaid
stateDiagram-v2
    [*] --> DangGoiVon: deploy
    DangGoiVon --> DangGoiVon: contribute()
    DangGoiVon --> ThanhCong: hết hạn & totalRaised >= goal
    DangGoiVon --> ThatBai: hết hạn & totalRaised < goal
    DangGoiVon --> DaHuy: cancel() (còn hạn & totalRaised < goal)
    DaHuy --> DaHuy: refund() của từng người góp
    ThanhCong --> DaRutQuy: withdraw() (claimed = true)
    ThatBai --> ThatBai: refund() của từng người góp
    DaRutQuy --> [*]
```

## 4. Kiến trúc hợp đồng

### 4.1. Biến trạng thái

| Biến | Kiểu | Ý nghĩa |
| --- | --- | --- |
| `owner` | `address public immutable` | Địa chỉ người triển khai (chủ dự án) |
| `goal` | `uint256 public immutable` | Mục tiêu gọi vốn (wei) |
| `deadline` | `uint256 public immutable` | Mốc thời gian kết thúc (Unix timestamp, giây) |
| `totalRaised` | `uint256 public` | Tổng số tiền đã được góp qua `contribute()` |
| `claimed` | `bool public` | Owner đã rút quỹ hay chưa |
| `cancelled` | `bool public` | Chiến dịch đã bị owner hủy hay chưa |
| `contributions` | `mapping(address => uint256) public` | Số tiền mỗi địa chỉ đã góp |

`owner`, `goal`, `deadline` được khai báo `immutable`: chỉ gán một lần trong `constructor`, giá trị được nhúng thẳng vào bytecode nên đọc rẻ hơn biến storage thông thường và đảm bảo không thể bị sửa sau khi triển khai.

### 4.2. Sự kiện (Events)

| Event | Phát ra khi | Tham số |
| --- | --- | --- |
| `Contributed` | Có người góp tiền | `contributor` (indexed), `amount` |
| `Withdrawn` | Owner rút quỹ | `owner` (indexed), `amount` |
| `Refunded` | Người góp nhận hoàn tiền | `contributor` (indexed), `amount` |
| `Cancelled` | Owner hủy chiến dịch | `owner` (indexed), `totalRaised` tại thời điểm hủy |

Tham số `indexed` cho phép ứng dụng bên ngoài lọc lịch sử giao dịch theo địa chỉ ví.

### 4.3. Modifier

- `onlyOwner`: chặn mọi địa chỉ khác `owner`, gắn vào hàm `withdraw()` và `cancel()`.

### 4.4. Các hàm

| Hàm | Loại | Điều kiện | Tác dụng |
| --- | --- | --- | --- |
| `constructor(_goal, _durationInSeconds)` | — | `_goal > 0`, `_durationInSeconds > 0` | Gán `owner = msg.sender`, `goal`, `deadline = block.timestamp + _durationInSeconds` |
| `contribute()` | `external payable` | Chưa bị hủy, còn hạn, `msg.value > 0` | Cộng vào `contributions[msg.sender]` và `totalRaised`, phát `Contributed` |
| `withdraw()` | `external onlyOwner` | Chưa bị hủy, hết hạn, `totalRaised >= goal`, `!claimed` | Đặt `claimed = true`, chuyển toàn bộ số dư cho owner, phát `Withdrawn` |
| `refund()` | `external` | Đã bị hủy; hoặc hết hạn và `totalRaised < goal`. Người gọi phải có đóng góp | Đặt phần góp về 0, chuyển trả lại cho người gọi, phát `Refunded` |
| `cancel()` | `external onlyOwner` | Chưa bị hủy, còn hạn, `totalRaised < goal` | Đặt `cancelled = true`, phát `Cancelled` |
| `getTimeLeft()` | `external view` | — | Số giây còn lại đến `deadline` (0 nếu đã hết hạn) |
| `getContractBalance()` | `external view` | — | Số ETH contract đang giữ |
| `isGoalReached()` | `external view` | — | `totalRaised >= goal` |

Ngoài ra Solidity tự sinh getter cho các biến `public`: `owner()`, `goal()`, `deadline()`, `totalRaised()`, `claimed()`, `cancelled()`, `contributions(address)`.

### 4.5. Thông báo lỗi

| Thông báo | Hàm | Nguyên nhân |
| --- | --- | --- |
| `So tien muc tieu phai lon hon 0` | constructor | `_goal = 0` |
| `Thoi gian chien dich phai lon hon 0` | constructor | `_durationInSeconds = 0` |
| `Chien dich da bi huy` | `contribute`, `withdraw` | Góp tiền hoặc rút quỹ sau khi chiến dịch đã bị hủy |
| `Chien dich da ket thuc` | `contribute`, `cancel` | Góp hoặc hủy sau `deadline` |
| `Ban phai dong gop so tien lon hon 0` | `contribute` | `msg.value = 0` |
| `Chi nguoi so huu moi dung duoc ham nay` | `withdraw`, `cancel` | Người gọi không phải owner |
| `Chien dich chua ket thuc` | `withdraw`, `refund` | Gọi trước `deadline` (với `refund`: khi chiến dịch chưa bị hủy) |
| `Chua dat muc tieu` | `withdraw` | `totalRaised < goal` |
| `Quy da duoc rut` | `withdraw` | Rút lần thứ hai |
| `Giao dich that bai` | `withdraw` | Chuyển ETH cho owner thất bại |
| `Da dat muc tieu, ban khong the yeu cau hoan tien` | `refund` | Chiến dịch đã thành công |
| `Chua co dong gop nao de hoan tien` | `refund` | Không góp hoặc đã được hoàn tiền |
| `Hoan tien that bai` | `refund` | Chuyển ETH cho người góp thất bại |
| `Chien dich da bi huy truoc do` | `cancel` | Hủy lần thứ hai |
| `Da dat muc tieu, khong the huy` | `cancel` | Owner hủy khi đã đạt mục tiêu |

## 5. Bảo mật

### 5.1. Chống tấn công Reentrancy bằng mẫu Checks – Effects – Interactions (CEI)

Tấn công reentrancy xảy ra khi contract gửi ETH cho một contract độc hại **trước** khi cập nhật trạng thái. Hàm `receive()` của kẻ tấn công gọi ngược lại `refund()` trong lúc đang nhận tiền; vì số dư chưa được đặt về 0 nên điều kiện vẫn đúng và quỹ bị rút cạn (đây chính là lỗ hổng trong vụ The DAO năm 2016).

Cả `withdraw()` và `refund()` đều tuân thủ đúng thứ tự CEI:

```solidity
function refund() external {
    // 1. Checks: kiểm tra mọi điều kiện
    if (!cancelled) { // Bị hủy thì được hoàn tiền ngay
        require(block.timestamp >= deadline, "Chien dich chua ket thuc");
        require(totalRaised < goal, "Da dat muc tieu, ban khong the yeu cau hoan tien");
    }
    uint256 contributedAmount = contributions[msg.sender];
    require(contributedAmount > 0, "Chua co dong gop nao de hoan tien");

    // 2. Effects: cập nhật trạng thái TRƯỚC khi chuyển tiền
    contributions[msg.sender] = 0;

    // 3. Interactions: tương tác bên ngoài sau cùng
    (bool success, ) = payable(msg.sender).call{value: contributedAmount}("");
    require(success, "Hoan tien that bai");

    emit Refunded(msg.sender, contributedAmount);
}
```

Nếu kẻ tấn công gọi lại `refund()` trong lúc nhận tiền, `contributions[msg.sender]` đã bằng 0 nên lời gọi lồng bị revert. Tương tự, `withdraw()` đặt `claimed = true` trước khi chuyển tiền nên không thể rút hai lần.

### 5.2. Dùng `.call` thay cho `.transfer()` / `.send()`

`.transfer()` và `.send()` chỉ chuyển kèm cố định 2300 gas, có thể thất bại nếu người nhận là smart contract (ví dụ ví đa chữ ký) có logic trong `receive()`. Contract dùng `.call{value: ...}("")` và kiểm tra kết quả bằng `require(success, ...)`; việc dùng `.call` an toàn vì đã có CEI bảo vệ ở mục 5.1.

### 5.3. So sánh mục tiêu bằng `totalRaised` thay vì `address(this).balance`

ETH có thể bị "ép" gửi vào bất kỳ contract nào mà không qua hàm nào (ví dụ bằng `selfdestruct` của một contract khác). Nếu điều kiện thành công dựa trên `address(this).balance`, kẻ xấu có thể ép ETH vào để chiến dịch "đạt mục tiêu" giả, khiến người góp mất quyền hoàn tiền. Contract dùng biến `totalRaised`, chỉ tăng qua `contribute()`, nên kết quả chiến dịch chỉ phụ thuộc vào tiền góp hợp lệ.

### 5.4. Không có `receive()` / `fallback()`

Contract không khai báo `receive()` hay `fallback()`, nên ETH gửi thẳng vào địa chỉ contract (không gọi `contribute()`) sẽ bị từ chối. Mọi khoản góp đều đi qua `contribute()`, được ghi vào `contributions` và kiểm tra hạn chót.

### 5.5. Phân quyền và ràng buộc thời gian

- `onlyOwner` đảm bảo chỉ chủ dự án rút được quỹ hoặc hủy chiến dịch.
- `cancel()` **không chuyển tiền cho ai**, chỉ chuyển chiến dịch sang trạng thái cho phép hoàn tiền. Owner không thể lợi dụng việc hủy để chiếm quỹ: sau khi hủy, `withdraw()` luôn bị chặn. Owner cũng không thể hủy khi đã đạt mục tiêu hoặc đã hết hạn, nên không thể "lật kèo" một chiến dịch đã thành công.
- `contribute()` dùng `block.timestamp < deadline`, còn `withdraw()`/`refund()` dùng `block.timestamp >= deadline`: hai khoảng thời gian không chồng lấn, không có thời điểm nào vừa góp được vừa rút được.
- Solidity 0.8.x tự kiểm tra tràn số (overflow/underflow), không cần thư viện SafeMath.

## 6. Hướng dẫn triển khai và sử dụng trên Remix

1. Mở Remix IDE, tạo file `Crowdfunding.sol` và dán mã nguồn.
2. Tab **Solidity Compiler**: chọn compiler `0.8.34`, bật **Enable optimization** với `runs = 200`, bấm **Compile**.
3. Tab **Deploy & Run Transactions**: chọn môi trường **Remix VM**, chọn Account 1 làm owner.
4. Nhập tham số constructor và bấm **Deploy**:
   - `_goal`: tính bằng **wei**. Ví dụ 5 ETH = `5000000000000000000`.
   - `_durationInSeconds`: ví dụ `120` (2 phút) để dễ chờ hết hạn khi thử nghiệm.
5. Góp tiền: chọn Account 2/3, nhập số tiền vào ô **VALUE** (chọn đơn vị `Ether`), bấm `contribute`.
6. Theo dõi: gọi `getTimeLeft`, `totalRaised`, `isGoalReached`, `contributions(<địa chỉ>)`.
7. Sau khi hết hạn:
   - Nếu đạt mục tiêu: chọn Account 1, bấm `withdraw`.
   - Nếu không đạt: chọn từng tài khoản đã góp, bấm `refund`.
8. Hủy chiến dịch (tùy chọn): trước khi hết hạn và khi chưa đạt mục tiêu, chọn Account 1 và bấm `cancel`. Sau đó từng người góp bấm `refund` để nhận lại tiền ngay.

> **Lưu ý:** `block.timestamp` chỉ thay đổi khi có block mới. Nếu `getTimeLeft()` chưa về 0 dù đã chờ đủ thời gian, hãy thực hiện một giao dịch bất kỳ để tạo block mới rồi kiểm tra lại.

## 7. Kiểm thử

### 7.1. Kịch bản kiểm thử trên Remix VM

Thiết lập: Account 1 = owner, Account 2 và 3 = contributor, `_durationInSeconds = 120`.

- **Kịch bản thành công:** `goal = 5 ETH`; Account 2 góp 2 + 1 ETH, Account 3 góp 3 ETH (tổng 6 ETH).
- **Kịch bản thất bại:** `goal = 10 ETH`; Account 2 góp 2 ETH, Account 3 góp 3 ETH (tổng 5 ETH).

| STT | Kịch bản | Tài khoản | Kết quả mong đợi | Kết quả |
| :-: | --- | --- | --- | :-: |
| 1 | Góp `0` ETH | Account 2 | Revert `Ban phai dong gop so tien lon hon 0` | ✅ Đạt |
| 2 | Góp hợp lệ trước hạn, nhiều lần, nhiều ví | Account 2, 3 | `contributions` = 3 ETH mỗi ví, `totalRaised` = 6 ETH, có event `Contributed` | ✅ Đạt |
| 3 | Góp sau khi hết hạn | Account 2 | Revert `Chien dich da ket thuc` | ✅ Đạt |
| 4 | Người không phải owner gọi `withdraw()` | Account 2 | Revert `Chi nguoi so huu moi dung duoc ham nay` | ✅ Đạt |
| 5 | Đạt mục tiêu → hết hạn → owner `withdraw()` | Account 1 | Owner nhận đủ 6 ETH, `claimed = true`, số dư contract = 0, có event `Withdrawn` | ✅ Đạt |
| 6 | Owner `withdraw()` lần 2 | Account 1 | Revert `Quy da duoc rut` | ✅ Đạt |
| 7 | `refund()` khi chiến dịch đã đạt mục tiêu | Account 2 | Revert `Da dat muc tieu, ban khong the yeu cau hoan tien` | ✅ Đạt |
| 8 | Chưa đạt mục tiêu → hết hạn → owner `withdraw()` | Account 1 | Revert `Chua dat muc tieu` | ✅ Đạt |
| 9 | Chưa đạt mục tiêu → hết hạn → `refund()` | Account 2, 3 | Nhận lại đúng 2 ETH / 3 ETH, `contributions` về 0, có event `Refunded` | ✅ Đạt |
| 10 | `refund()` lần 2 | Account 2 | Revert `Chua co dong gop nao de hoan tien` | ✅ Đạt |

### 7.2. Kiểm thử bổ sung

| STT | Kịch bản | Kết quả mong đợi | Kết quả |
| :-: | --- | --- | :-: |
| 11 | Deploy với `_goal = 0` | Revert `So tien muc tieu phai lon hon 0` | ✅ Đạt |
| 12 | Deploy với `_durationInSeconds = 0` | Revert `Thoi gian chien dich phai lon hon 0` | ✅ Đạt |
| 13 | Owner `withdraw()` trước hạn dù đã đạt mục tiêu | Revert `Chien dich chua ket thuc` | ✅ Đạt |
| 14 | `refund()` trước hạn | Revert `Chien dich chua ket thuc` | ✅ Đạt |
| 15 | Tài khoản chưa từng góp gọi `refund()` | Revert `Chua co dong gop nao de hoan tien` | ✅ Đạt |
| 16 | Contract tấn công gọi lại `refund()` trong `receive()` (reentrancy) | Kẻ tấn công chỉ nhận lại đúng phần mình góp, lời gọi lồng thất bại, tiền của người khác không bị ảnh hưởng | ✅ Đạt |
| 17 | Ép 10 ETH vào contract bằng `selfdestruct` khi mới góp 1 ETH / mục tiêu 5 ETH | `isGoalReached() = false`, người góp vẫn được hoàn tiền | ✅ Đạt |

### 7.3. Kiểm thử chức năng hủy chiến dịch

Thiết lập: `goal = 10 ETH`; Account 2 góp 2 ETH, Account 3 góp 3 ETH, sau đó owner hủy khi còn hạn.

| STT | Kịch bản | Tài khoản | Kết quả mong đợi | Kết quả |
| :-: | --- | --- | --- | :-: |
| 18 | Người không phải owner gọi `cancel()` | Account 2 | Revert `Chi nguoi so huu moi dung duoc ham nay` | ✅ Đạt |
| 19 | `refund()` khi chưa hủy và còn hạn | Account 2 | Revert `Chien dich chua ket thuc` | ✅ Đạt |
| 20 | Owner `cancel()` khi còn hạn, chưa đạt mục tiêu | Account 1 | `cancelled = true`, có event `Cancelled(owner, 5 ETH)` | ✅ Đạt |
| 21 | Owner `cancel()` lần 2 | Account 1 | Revert `Chien dich da bi huy truoc do` | ✅ Đạt |
| 22 | Góp tiền sau khi hủy | Account 2 | Revert `Chien dich da bi huy` | ✅ Đạt |
| 23 | `refund()` ngay sau khi hủy (chưa hết hạn) | Account 2 | Nhận lại đúng 2 ETH, `contributions` về 0 | ✅ Đạt |
| 24 | `refund()` lần 2 sau khi hủy | Account 2 | Revert `Chua co dong gop nao de hoan tien` | ✅ Đạt |
| 25 | Owner `withdraw()` sau khi hủy (đã hết hạn) | Account 1 | Revert `Chien dich da bi huy` | ✅ Đạt |
| 26 | `refund()` sau khi hủy và đã hết hạn | Account 3 | Nhận lại đúng 3 ETH, số dư contract = 0 | ✅ Đạt |
| 27 | Owner `cancel()` khi đã đạt mục tiêu (`goal = 5 ETH`, đã góp 5 ETH) | Account 1 | Revert `Da dat muc tieu, khong the huy` | ✅ Đạt |
| 28 | Owner `cancel()` sau `deadline` | Account 1 | Revert `Chien dich da ket thuc` | ✅ Đạt |
| 29 | Owner `cancel()` khi chưa ai góp tiền | Account 1 | `cancelled = true` | ✅ Đạt |

### 7.4. Hình ảnh minh chứng

_(Chèn ảnh chụp màn hình Remix: kết quả biên dịch, triển khai, log event và các giao dịch bị revert của từng test case.)_

## 8. Hạn chế và hướng phát triển

### 8.1. Hạn chế đã biết

- **Đơn vị nhập `goal` là wei:** người dùng phải nhập số có 18 chữ số 0 cho mỗi ETH, dễ nhầm lẫn khi thao tác trên Remix.
- **ETH bị ép gửi vào bị kẹt khi chiến dịch thất bại:** ETH gửi qua `selfdestruct` không thuộc về người góp nào nên không thể hoàn trả. Khi chiến dịch thành công thì owner nhận cả phần này vì `withdraw()` chuyển toàn bộ số dư.
- **Phụ thuộc `block.timestamp`:** validator có thể lệch timestamp vài giây. Sai số này không đáng kể với chiến dịch kéo dài hàng giờ hoặc hàng ngày.
- **Mỗi contract chỉ quản lý một chiến dịch.**

### 8.2. Hướng phát triển

- Quản lý nhiều chiến dịch trong một contract bằng `struct Campaign` và `mapping(uint256 => Campaign)`.
- Triển khai lên testnet Sepolia qua MetaMask và xác minh mã nguồn trên Etherscan.
- Xây dựng giao diện web (HTML/JS + `ethers.js`) để người dùng nhập số tiền bằng ETH thay vì wei.
- Dùng custom errors (`error GoalNotReached();`) thay cho chuỗi `require` để tiết kiệm gas.

## 9. Kết luận

Hợp đồng `Crowdfunding` đáp ứng yêu cầu đề bài: gọi vốn có mục tiêu và hạn thời gian, tự động phân xử hai nhánh thành công (owner rút quỹ) và thất bại (người góp được hoàn tiền) mà không cần bên trung gian. Ngoài ra, chủ dự án có thể hủy chiến dịch trước hạn để người góp nhận lại tiền sớm, nhưng không thể lợi dụng việc hủy để chiếm quỹ. Hợp đồng áp dụng các thực hành bảo mật quan trọng của Solidity: mẫu Checks – Effects – Interactions chống reentrancy, chuyển ETH bằng `.call`, phân quyền bằng `modifier`, dùng `immutable` cho tham số cố định, ghi log bằng event và tính mục tiêu theo `totalRaised` để không bị thao túng bởi ETH ép gửi.

## Tài liệu tham khảo

- Solidity Documentation – <https://docs.soliditylang.org/>
- Remix IDE Documentation – <https://remix-ide.readthedocs.io/>
- Solidity by Example – Re-Entrancy – <https://solidity-by-example.org/hacks/re-entrancy/>
- Consensys – Smart Contract Best Practices – <https://consensys.github.io/smart-contract-best-practices/>
