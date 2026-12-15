# Aseprite 3D Renderer

Extension Lua này render mesh OBJ ngay trong Aseprite bằng rasterizer phần mềm Lua, rồi tạo một sprite indexed mới. Nó không tạo viewport 3D tương tác: Aseprite không cung cấp API plugin để thêm viewport 3D GPU hoàn chỉnh. Bạn có thể đổi góc xoay và render lại để tạo các góc nhìn hoặc frame khác.

## Cài đặt

1. Đặt `aseprite_3d_renderer.lua` trong thư mục Scripts của Aseprite. Mở thư mục qua **Edit > Preferences > Extensions > Scripts > Open Scripts Folder** (tên menu có thể khác theo phiên bản).
2. Khởi động lại Aseprite hoặc dùng lệnh **Rescan Scripts**.
3. Chọn **File > Scripts > aseprite_3d_renderer**.
4. Chọn file `.obj`, đặt kích thước sprite và góc xoay, rồi bấm **Render 3D**.

## Định dạng và giới hạn

- Đọc OBJ ASCII với đỉnh `v` và mặt `f`; mặt đa giác được chia tam giác. OBJ chỉ cần mesh; texture, vật liệu MTL, normals và UV chưa được dùng.
- Có z-buffer, ánh sáng Lambert đơn giản và tùy chọn phép chiếu phối cảnh. Kết quả là ảnh pixel indexed 16 màu, nền trong suốt.
- Đây là renderer một lần cho mỗi góc nhìn. Không có chỉnh sửa mesh, rig, texture mapping hay xem trước 3D tương tác.
- Aseprite API thay đổi giữa các phiên bản; nếu script API không tương thích, xem thông báo lỗi của Aseprite và phiên bản ứng dụng.

