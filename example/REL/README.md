# Ví dụ REL trong Chương 1

`REL.use` khai báo cấu trúc REL và ba bất biến minh họa. Các trạng thái được tạo sau khi nạp đặc tả:

| Tệp | Trạng thái | Kết quả kiểm tra |
| --- | --- | --- |
| `REL.soil` | Một quan hệ có hai thuộc tính, trong đó một thuộc tính được đánh dấu là khóa. | Cả ba bất biến được thỏa mãn. |
| `REL-violation.soil` | Trạng thái trên cùng `relation2` chưa có thuộc tính. | `relation2` vi phạm `REL_HAS_ATTR` và `REL_HAS_KEY`. |
| `REL-undefined.soil` | Một quan hệ có một thuộc tính chưa được gán `isKey`. | `relation1` vi phạm `REL_HAS_KEY`. |

Mỗi tệp SOIL mô tả một trạng thái độc lập, cần thực hiện trên mô hình vừa nạp. Hình `figures/use-rel-interface.png` của khóa luận được lấy từ USE khi chạy `REL-violation.soil`. Đặc tả và các lệnh đã được kiểm tra bằng bản USE trong dự án, có phiên bản chạy là 7.1.1.

`REL-extended.soil` tạo trạng thái của Mục 1.5, với các quan hệ `Person`, `Order`, `Item` và thuộc tính `code` chưa được gán `isKey`. Kết quả USE: `REL_HAS_ATTR` báo `relation2`; `REL_HAS_KEY` báo `relation2`, `relation3`, với thân bất biến tại `relation3` bằng `false`.

`REL-extended.cypher` tạo đồ thị minh họa tương ứng. Hai truy vấn `REL_HAS_ATTR.cypher` và `REL_HAS_KEY-direct.cypher` đều trả `relation2` trên Neo4j 2026.06.0 Community, Cypher 5. Cách dịch trực tiếp của bất biến thứ hai bỏ sót `relation3`; các kết quả chạy được lưu trong hai tệp JSON đi kèm.
