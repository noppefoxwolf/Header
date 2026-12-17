import UIKit
import Header
import SwiftUI

private enum Section: Int {
    case items
}

private struct Item: Hashable {
    let identifier = UUID()
    let username: String
    let text: String
    let timestamp: Date
    let imageName: String?
}

@MainActor
private struct PostRow: View {
    private static let relativeDateFormatter = RelativeDateTimeFormatter()

    let item: Item

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "person.circle.fill")
                .font(.system(size: 36))
                .foregroundStyle(.gray)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(item.username)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text(Self.relativeDateFormatter.localizedString(for: item.timestamp, relativeTo: Date()))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(item.text)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
                if let name = item.imageName {
                    Image(systemName: name)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity)
                        .frame(height: 160)
                        .background(.black)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .foregroundStyle(.secondary)
                }
                
                HStack(spacing: 16) {
                    Label("Like", systemImage: "heart")
                    Label("Comment", systemImage: "bubble.right")
                    Spacer()
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.top, 4)
            }
        }
        .padding()
    }
}

final class CollectionViewController: UICollectionViewController {
    private let listLayout = UICollectionViewCompositionalLayout.list(using: .init(appearance: .plain))
    private let initialTitle: String
    private let cellCount: Int
    private let applyDelay: TimeInterval
    private let refreshControlEnabled: Bool
    
    private let cellRegistration = UICollectionView.CellRegistration(
        handler: { (cell: UICollectionViewListCell, indexPath, item: Item) in
            cell.contentConfiguration = UIHostingConfiguration {
                PostRow(item: item)
            }
            .background(.background)
            .margins(.all, 0)
        }
    )
    
    private lazy var dataSource: UICollectionViewDiffableDataSource<Section, Item> = {
        let registration = cellRegistration
        return UICollectionViewDiffableDataSource(
            collectionView: collectionView,
            cellProvider: { collectionView, indexPath, item in
                collectionView.dequeueConfiguredReusableCell(
                    using: registration,
                    for: indexPath,
                    item: item
                )
            }
        )
    }()
    
    init(title: String = "タイムライン", cellCount: Int = 100, applyDelay: TimeInterval = 0, refreshControlEnabled: Bool = false) {
        self.initialTitle = title
        self.cellCount = max(0, cellCount)
        self.applyDelay = max(0, applyDelay)
        self.refreshControlEnabled = refreshControlEnabled
        super.init(collectionViewLayout: UICollectionViewLayout())
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        collectionView.setCollectionViewLayout(listLayout, animated: false)
        collectionView.alwaysBounceVertical = true
        collectionView.backgroundColor = .systemBackground
        collectionView.dataSource = dataSource
        if refreshControlEnabled {
            let refreshControl = UIRefreshControl()
            refreshControl.addAction(
                UIAction { [weak refreshControl] _ in
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(800))
                        refreshControl?.endRefreshing()
                    }
                },
                for: .valueChanged
            )
            collectionView.refreshControl = refreshControl
        }
        self.title = initialTitle
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Edit")
        
        if applyDelay == 0 {
            applySnapshot()
            return
        }
        let delay = applyDelay
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            self?.applySnapshot()
        }
    }
}

private extension CollectionViewController {
    func applySnapshot() {
        var snapshot = NSDiffableDataSourceSnapshot<Section, Item>()
        snapshot.appendSections([.items])
        let sampleTexts = [
            "Beautiful weather today! Just went for a walk ☀️",
            "Found a new cafe. The latte was fantastic ☕️",
            "Learning Swift. Diffable Data Source is so handy.",
            "Sharing a photo 📷",
            "Time to start the year-end cleanup!"
        ]
        let now = Date()
        let items: [Item] = (0..<cellCount).map { (idx: Int) -> Item in
            let username: String = "user_\(idx % 7)"
            let textIndex: Int = idx % sampleTexts.count
            let text: String = sampleTexts[textIndex]
            let secondsOffset: Int = idx * 600
            let timeInterval: TimeInterval = -TimeInterval(secondsOffset)
            let timestamp: Date = now.addingTimeInterval(timeInterval)
            let imageName: String? = (idx % 3 == 0) ? "photo" : nil
            return Item(
                username: username,
                text: text,
                timestamp: timestamp,
                imageName: imageName
            )
        }
        snapshot.appendItems(items, toSection: .items)
        dataSource.apply(snapshot)
    }
}

extension CollectionViewController: HeaderViewControllerDelegate {
    func headerViewController(_ headerViewController: HeaderViewController, scrollStateDidChange state: HeaderViewController.ScrollState) {
        title = state.isContentViewOverlappingSafeArea ? "UICollectionViewController" : nil
    }
}

